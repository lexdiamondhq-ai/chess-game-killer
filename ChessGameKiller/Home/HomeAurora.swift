import ChessKit
import SwiftUI
import UIKit

/// The Aurora home (Alex's pick, 2026-11-07: "Spotlight" with "Bento" tiles). Your game is the
/// hero: a clean flat board (the Gilded board with the app's cut-out pieces) under one serif
/// line and a gold button; swipe sideways to your other games, the next one peeking at the
/// right. Under it, rows for Today's Move, Puzzles, Coach Leo and the game of the day; Analyze
/// is the gold knight in the bar (one button for it, Alex 2026-11-08). The room is deep ink
/// with a soft violet, rose and gold glow and fine gold engraved rings, or ivory by day. A glass tab bar with the gold knight beside it.
struct HomeAuroraInfo {
    var stage: HomeStageInfo
    /// Every game still going, your move first. Empty when none is.
    var games: [HomeCurrentGame]
    /// The 3D board turning at the top: its look and the game's pieces.
    var look: SculptedLook
    var pieces: [Piece]
    /// Your finest move of the week, framed, when you played one.
    var finest: HomeFinestMove? = nil
    /// Your Chess DNA, once it has been read from your games.
    var dna: ChessDNA? = nil
    /// The people you play by @username, newest first: their faces sit on the Play a friend row.
    var people: [FriendPerson] = []
    /// Your army, for its half of the gold ribbon under Next game.
    var army: HomeAuroraRibbon.Army? = nil
}

struct HomeAuroraActions {
    var stage: HomeStageActions
    /// Opens one of your games.
    var open: (HomeCurrentGame) -> Void
    /// Starts a game against one of the five rivals.
    var playRival: (MatchController.Level) -> Void = { _ in }
    /// Opens the New Game sheet on this rival, for Options on a rival swiped to.
    var options: (MatchController.Level) -> Void = { _ in }
    /// Opens the rivals' hall, on this rival or on the one up next.
    var rivals: (MatchController.Level?) -> Void = { _ in }
    /// Opens your Chess DNA.
    var chessDNA: () -> Void = {}
    /// Opens Puzzles.
    var puzzles: () -> Void = {}
    /// Opens one of your finished games in Rewind.
    var replay: (UUID, Int?) -> Void = { _, _ in }
    /// Opens your army.
    var army: () -> Void = {}
    /// Plays the rival the army's quest names (to free a piece, or to help one rank up).
    var armyQuest: (MatchController.Level) -> Void = { _ in }
    /// Sends a friend a game by link; nil when the app can't reach other players.
    var friend: (() -> Void)? = nil
    /// Sends this friend a game at once, with the clock and side you used last.
    var challengeFriend: (FriendPerson) -> Void = { _ in }
    /// The gold knight's menu opened: the note that says to tap the knight has done its work.
    var knightMenuOpened: () -> Void = {}
    /// Opens the road to the throne, from the Rating (Alex picked it, 2026-11-29).
    var road: (() -> Void)? = nil
}

/// Aurora's colors: daytime cream, calm warm stone (Middle), and night espresso.
struct HomeAuroraPalette {
    let mode: HomeToneMode
    var dark: Bool { mode == .dark }
    var middle: Bool { mode == .middle }

    init(mode: HomeToneMode) {
        self.mode = mode
    }

    init(dark: Bool) {
        self.mode = dark ? .dark : .light
    }

    // Dark is architectural obsidian & smoked glass (matching Trophy Hall); Middle is the
    // soft warm stone of HomeTone.middle so Settings > Appearance > Middle visibly changes Home.
    var bg: Color {
        switch mode {
        case .dark: return Color(hex: 0x0D0E11)
        case .middle: return Color(hex: 0xD9D0C2)
        case .light: return Color(hex: 0xF5F2EC)
        }
    }
    var bgLow: Color {
        switch mode {
        case .dark: return Color(hex: 0x111216)
        case .middle: return Color(hex: 0xCEC4B4)
        case .light: return Color(hex: 0xECE7DE)
        }
    }
    var ink: Color {
        switch mode {
        case .dark: return Color(hex: 0xF5F0E6)
        case .middle: return Color(hex: 0x22201C)
        case .light: return Color(hex: 0x1C1813)
        }
    }
    var ink2: Color { ink.opacity(dark ? 0.74 : 0.72) }
    var ink3: Color { ink.opacity(dark ? 0.54 : 0.52) }
    var line: Color {
        switch mode {
        case .dark: return Color.white.opacity(0.11)
        case .middle: return Color(hex: 0x22201C).opacity(0.14)
        case .light: return Color(hex: 0x1C1813).opacity(0.10)
        }
    }
    var glass: Color {
        switch mode {
        case .dark: return Color.white.opacity(0.065)
        case .middle: return Color(hex: 0xECE5D9).opacity(0.78)
        case .light: return Color.white.opacity(0.76)
        }
    }
    var glassHi: Color {
        switch mode {
        case .dark: return Color.white.opacity(0.15)
        case .middle: return Color(hex: 0xF5EFE4)
        case .light: return Color.white
        }
    }
    /// A card's body: smoked obsidian glass in dark mode, warm stone in middle, pure porcelain in light.
    var card: Color {
        switch mode {
        case .dark: return Color(hex: 0x16171C)
        case .middle: return Color(hex: 0xE8E0D4)
        case .light: return Color.white
        }
    }
    /// The page that slides up over the board.
    var sheet: Color {
        switch mode {
        case .dark: return Color(hex: 0x0E0F13).opacity(0.97)
        case .middle: return Color(hex: 0xDED5C7).opacity(0.98)
        case .light: return Color(hex: 0xF6F3ED).opacity(0.98)
        }
    }
    /// The metal and the three jewels, run rich: satin champagne gold, ruby, amethyst and jade.
    var gold: Color {
        switch mode {
        case .dark: return Color(hex: 0xE8C27A)
        case .middle: return Color(hex: 0x8C6224)
        case .light: return Color(hex: 0xAE761C)
        }
    }
    /// The gold Home's words are written in. On the light page it is the deeper gold every
    /// other page writes in (`Polish.goldInk`), so a small label reads (5.6 to 1 on a white
    /// card, where Home's own gold gave 3.9) and Home's words match Learn's. Lines, dots and
    /// rims keep `gold`: the deep ink goes olive in a small solid shape. Dark is unchanged.
    var goldInk: Color { dark ? gold : Polish.goldInk(dark: false) }
    /// The Chess DNA card's two chips, in the stones Learn's own chips wear: emerald for the
    /// weapon and carnelian for the leak (they were teal and rose here, green and orange there).
    var weapon: Color { StoneInk.emerald.color(dark: dark) }
    var leak: Color { StoneInk.carnelian.color(dark: dark) }
    var rose: Color { dark ? Color(hex: 0xFF6688) : Color(hex: 0xD9335E) }
    var violet: Color { dark ? Color(hex: 0x9B7CFF) : Color(hex: 0x603CEA) }
    var teal: Color { dark ? Color(hex: 0x2FE2C2) : Color(hex: 0x089F84) }
    var shadow: Color { .black.opacity(dark ? 0.45 : (middle ? 0.16 : 0.12)) }
    var glow: Double { dark ? 1.3 : (middle ? 0.52 : 0.65) }

    static let goldButton = LinearGradient(colors: [Color(hex: 0xF6DEA3), Color(hex: 0xC99B4E)],
                                           startPoint: .top, endPoint: .bottom)
    static let roseTile = LinearGradient(colors: [Color(hex: 0xFFB86B), Color(hex: 0xF0708A)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
    static let violetTile = LinearGradient(colors: [Color(hex: 0x8B6CFF), Color(hex: 0x4C8DFF)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
    static let tealTile = LinearGradient(colors: [Color(hex: 0x3FD1B8), Color(hex: 0x2E8C9E)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
    static let goldTile = LinearGradient(colors: [Color(hex: 0xE8C27A), Color(hex: 0xB0763A)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct HomeAuroraView: View {
    let tone: HomeTone
    let info: HomeAuroraInfo
    let actions: HomeAuroraActions
    var rises: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.weatherRests) private var homeCovered
    @AppStorage("haptics") private var hapticsOn = true
    /// The tiles that grow into their screens say so as they are tapped.
    @Environment(\.homeZoomMark) private var markZoom
    @State private var music = HomeMusic.shared
    @State private var boardStage = SculptedStage()
    /// How far the page has been pulled up over the board, in points.
    @State private var pulled: CGFloat = 0
    /// The header's height, so it knows when the page's top edge reaches it.
    @State private var headerHeight: CGFloat = 52
    /// Which position of the game of the day the turning board shows: the clock moves it on.
    /// Nil until Home plays its first move: one move behind the clock.
    @State private var boardFrame: Int?
    /// The rival in front on the Up next card, as you swipe through them. Nil: the one up next.
    @State private var rivalShown: MatchController.Level?
    /// How far the bottom bar has slid away, 0 (all there) to 1 (gone below the screen): it
    /// slides down as you scroll down and back up as you scroll up (Alex picked A, 2026-12-10).
    @State private var barHidden: CGFloat = 0
    /// Adds up the page's travel, so a slow scroll up brings the bar back too.
    @State private var barScroll = HomeBarScroll()
    /// The rival card really in front in the pager, read from where it has been scrolled to:
    /// the gold dashes follow it. Nil until the pager is laid out.
    @State private var rivalFront: MatchController.Level?
    /// The pager has been seen standing on the rival it should open on.
    @State private var rivalPlaced = false
    @State private var rivalPlaceTries = 0
    /// How far down the page the Next game card ends, so Resume can be kept clear of the
    /// fade above the bottom bar.
    @State private var nextGameBottom: CGFloat = 0
    /// Counts the taps on Today, each of which scrolls the page back to its top.
    @State private var toTop = 0
    /// The gold knight's ironwork menu is out, and where the knight sits for its branches.
    @State private var knightMenuOpen = false
    /// The army's film has been watched: Home's "Meet your army" card goes.
    @AppStorage(ArmyExplainer.key) private var armyFilmSeen = false
    @State private var watchingArmyFilm = false
    @State private var knightCenter: CGPoint?
    @State private var restingKnightCenter: CGPoint?
    @State private var lockedKnightOrigin: CGPoint?
    @State private var boardDive: CGFloat = 0
    @State private var diving = false
    @State private var sectionsEntered = false
    private static let pageTop = "home.pageTop"
    private static let pageSpace = "home.page"
    /// The space between the turning board and the page's top edge.
    private static let pageGap: CGFloat = 18

    init(tone: HomeTone, info: HomeAuroraInfo, actions: HomeAuroraActions, rises: Bool = false) {
        self.tone = tone
        self.info = info
        self.actions = actions
        self.rises = rises
        let immediate = !rises || Welcome.isUnderTest || UIAccessibility.isReduceMotionEnabled
        _sectionsEntered = State(initialValue: immediate)
    }

    private var palette: HomeAuroraPalette { HomeAuroraPalette(mode: tone.mode) }
    private var stage: HomeStageInfo { info.stage }
    /// Pauses the 3D turning board and rival weather when Home is covered by another screen or backgrounded.
    private var animationsPaused: Bool { reduceMotion || homeCovered || scenePhase != .active }

    /// Your games, or the next game when none is going. Only games: Today's Move and the game
    /// of the day are rows under For today (Alex, 2026-11-08).
    /// The games you're playing live under For today now (Alex, 2026-11-10), so the top card is
    /// always the rival up next.
    private var cards: [HomeAuroraGameCard] {
        [HomeAuroraGameCard.next(stage.upNext, fen: stage.gameFEN)]
    }

    var body: some View {
        GeometryReader { geo in
            // Small enough that the name and the header sit clear above it.
            let usualBoard: CGFloat = max(230, geo.size.height * 0.34)
            // With a game under way the board gives up a little height when it must, so the
            // card's Resume stands clear of the fade above the bar without a scroll.
            let boardHeight: CGFloat = stage.upNext.inProgress
                ? HomeBottomFade.boardHeight(usual: usualBoard, screen: geo.size.height,
                                             cardBottom: nextGameBottom, gap: Self.pageGap)
                : usualBoard
            let lift: CGFloat = min(max(pulled / boardHeight, 0), 1)
            // The page's top edge, measured from the top of the screen under the status bar.
            let pageTop: CGFloat = boardHeight + 18 - pulled
            // The header gives way as the page's edge touches it, and comes back as the page
            // goes down again, following your finger both ways (Alex, 2026-11-08).
            let tuck: CGFloat = min(max((headerHeight + 6 - pageTop) / (headerHeight * 0.75), 0), 1)
            ZStack(alignment: .top) {
                HomeAuroraBackdrop(palette: palette)
                // The marble starts just under the header's gold line, never above it.
                // "Beauty of Chess" is cut into the slab under the board; it shows as the page
                // is pulled down.
                HomeAuroraMarble(palette: palette, carvingTop: boardHeight + 10,
                                 carving: Double(min(max(-pulled / 70, 0), 1)))
                    .frame(height: boardHeight + 130)
                    .padding(.top, 54)
                    .opacity(1 - 0.6 * Double(lift))
                spinningBoard(height: boardHeight, lift: lift)
                    .padding(.top, 58)
                ScrollViewReader { reader in
                    ScrollView(.vertical) {
                        VStack(spacing: 0) {
                            // The board shows through here. It plays the game of the day, so a tap
                            // on it opens that game, as its tile under For today does (Alex,
                            // 2026-11-11, audit pick H1: it used to start the next rival's film).
                            Color.clear
                                .frame(height: boardHeight + 58 - 40)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    // With no game of the day the board shows the next game, and plays it.
                                    if stage.masterpiece != nil { openMasterpiece() } else { diveAndRun(actions.stage.play) }
                                }
                                .accessibilityElement()
                                .accessibilityAddTraits(.isButton)
                                .accessibilityLabel(stage.masterpiece != nil ? "Game of the day" : "Play \(stage.upNext.level.rival.name)")
                                .onGeometryChange(for: CGFloat.self) { proxy in
                                    -proxy.frame(in: .scrollView).minY
                                } action: { value in
                                    hideBar(from: pulled, to: value,
                                            tuckStart: boardHeight + 18 - headerHeight - 6)
                                    pulled = value
                                }
                                .id(Self.pageTop)
                            page
                                .coordinateSpace(.named(Self.pageSpace))
                        }
                    }
                    .scrollIndicators(.hidden)
                    // Today, tapped while Home is already showing, goes back to the top (Alex,
                    // 2026-11-11, audit pick H2: the button did nothing).
                    .onChange(of: toTop) { _, _ in
                        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .snappy(duration: 0.45)) {
                            reader.scrollTo(Self.pageTop, anchor: .top)
                        }
                    }
                }
                // Once the header has tucked away, a slim veil keeps the cards from running
                // sharp under the clock and battery.
                LinearGradient(colors: [palette.bg, palette.bg.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 14)
                    .ignoresSafeArea(edges: .top)
                    .opacity(Double(tuck))
                    .allowsHitTesting(false)
                header
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                    .background(alignment: .top) {
                        // The header gets a soft backing once the page covers the board.
                        LinearGradient(colors: [palette.bg, palette.bg.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 120)
                            .opacity(Double(lift))
                            .ignoresSafeArea(edges: .top)
                            .allowsHitTesting(false)
                    }
                    .opacity(1 - Double(tuck))
                    .offset(y: reduceMotion ? 0 : -14 * tuck)
                    .blur(radius: reduceMotion ? 0 : 4 * tuck)
                    .allowsHitTesting(tuck < 0.5)
                    .accessibilityHidden(tuck >= 1)
                VStack(spacing: 0) {
                    Spacer()
                    HomeAuroraTabBar(palette: palette, analyze: actions.stage.analyze, today: { toTop += 1 },
                                     learn: actions.stage.learn, rooms: actions.stage.rooms, you: actions.stage.you,
                                     play: openKnightMenu,
                                     knightAt: { pt in
                                         knightCenter = pt
                                         if barHidden == 0 { restingKnightCenter = pt }
                                     },
                                     menuOpen: knightMenuOpen)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                        .background(alignment: .bottom) {
                            // The cards fade into the room before they reach the bar, so nothing
                            // shows through or clashes behind it. The fade runs on under the bar
                            // to the very bottom of the screen: it used to stop at the bar's
                            // lower edge, and the page showed sharp by the home indicator.
                            let below: CGFloat = geo.safeAreaInsets.bottom
                            let fade: [Gradient.Stop] = HomeBottomFade.stops(below: below).map { stop in
                                Gradient.Stop(color: palette.bg.opacity(stop.strength), location: stop.location)
                            }
                            LinearGradient(stops: fade, startPoint: .top, endPoint: .bottom)
                                .frame(height: HomeBottomFade.height + below)
                                .offset(y: below)
                                // It leaves with the bar, so the page's end is not dimmed while
                                // the bar is away.
                                .opacity(1 - Double(barHidden))
                                .allowsHitTesting(false)
                        }
                        // The whole bar slides down off the screen as you read down the page, and
                        // back up the moment you scroll up (Alex, 2026-12-10, picked A: "add back
                        // in the disappearance of the bottom row when scrolling"). It replaces the
                        // accordion fold from 2026-11-26. With Reduce Motion it fades instead.
                        .offset(y: reduceMotion ? 0 : (HomeAuroraTabBar.coin + 40 + geo.safeAreaInsets.bottom) * barHidden)
                        .opacity(reduceMotion ? 1 - Double(barHidden) : 1)
                        .allowsHitTesting(barHidden < 0.5)
                        .accessibilityHidden(barHidden >= 1)
                }
                // Holding the gold knight grows gilded branches out to four doors (Alex, 2026-11-14).
                if knightMenuOpen, let knightOrigin = lockedKnightOrigin ?? restingKnightCenter ?? knightCenter {
                    HomeKnightBranchMenu(knight: knightOrigin, doors: HomeKnightDoor.list(online: actions.friend != nil),
                                         waiting: stage.day.played ? [] : [.todaysMove],
                                         pick: pickKnightDoor, close: closeKnightMenu)
                        .transition(.opacity)
                        .zIndex(5)
                }
            }
            .coordinateSpace(.named(HomeAuroraTabBar.space))
        }
        .environment(\.colorScheme, tone.scheme)
        // For the tap tests only (`-musicProbe YES`): says whether the strings are going.
        .overlay(alignment: .topLeading) {
            if HomeMusic.probes {
                Text(music.heard ? "Home music playing" : "Home music quiet")
                    .font(.system(size: 2))
                    .opacity(0.02)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("homeMusicProbe")
            }
        }
        .onAppear {
            SoundBoss.shared.homeIsUp(true)
            if !sectionsEntered {
                withAnimation(Motion.hero) { sectionsEntered = true }
            }
        }
        .onChange(of: homeCovered) { wasCovered, covered in
            guard wasCovered && !covered else { return }
            if !sectionsEntered {
                withAnimation(Motion.hero) { sectionsEntered = true }
            }
        }
        .onDisappear {
            SoundBoss.shared.homeIsUp(false)
            // Back on Home, the board stands one move behind the clock again and plays it.
            boardFrame = nil
            boardDive = 0
            diving = false
        }
        .task(id: "\(reduceMotion)-\(stage.masterpiece?.game.id ?? "")") { await playThrough() }
        // A scroll that stops partway would leave the bar half off the screen: once it has
        // rested a moment it settles all the way back or all the way gone.
        .task(id: barHidden) {
            guard barHidden > 0, barHidden < 1 else { return }
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            withAnimation(Self.barSettle) { barHidden = barHidden < 0.5 ? 0 : 1 }
        }
    }

    /// The bar coming back or settling on its own: a soft spring.
    private static let barSettle: Animation = .spring(response: 0.38, dampingFraction: 0.86)

    /// Scrolling down past where the header tucks away slides the bar off over about 80 points,
    /// following your finger; any scroll up, however slow, or a return above that point, brings
    /// it straight back.
    private func hideBar(from old: CGFloat, to new: CGFloat, tuckStart: CGFloat) {
        switch barScroll.step(from: old, to: new, tuckStart: tuckStart) {
        case .show:
            if barHidden > 0 { withAnimation(Self.barSettle) { barHidden = 0 } }
        case .hide(let share):
            barHidden = min(1, barHidden + share)
        case .stay:
            break
        }
    }

    /// The game of the day plays across the day (Alex, 2026-11-11): a full set at 7 am, the
    /// famous finish by 11 pm. Home opens one move behind the clock and plays it, so a piece
    /// moves (and, on a capture, tips over) as you arrive; then the board rests, taking each
    /// new move as the clock reaches it.
    private func playThrough() async {
        guard let masterpiece = stage.masterpiece else { return }
        guard !reduceMotion else { boardFrame = masterpiece.dayFrame(); return }
        var frame: Int = boardFrame ?? arrivalFrame(masterpiece)
        boardFrame = frame
        try? await Task.sleep(for: .seconds(1.4))
        while !Task.isCancelled {
            let due: Int = masterpiece.dayFrame()
            if frame < due {
                frame += 1
                boardFrame = frame
                try? await Task.sleep(for: .seconds(3.2))
            } else if frame > due {
                // Past midnight: the full set again.
                frame = due
                boardFrame = frame
            } else {
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    /// What stands on the turning board: the game of the day where the clock has it, or your
    /// game's pieces.
    private var boardPieces: [Piece] {
        guard let masterpiece = stage.masterpiece, !masterpiece.dayFrames.isEmpty else { return info.pieces }
        let frames: [String] = masterpiece.dayFrames
        let frame: Int = boardFrame ?? (reduceMotion ? masterpiece.dayFrame() : arrivalFrame(masterpiece))
        return PositionDraft(fen: frames[min(frame, frames.count - 1)])?.pieces ?? info.pieces
    }

    /// Where the board stands as Home opens: one move behind the clock, so that move plays.
    private func arrivalFrame(_ masterpiece: HomeMasterpiece) -> Int {
        max(masterpiece.dayFrame() - 1, 0)
    }

    // MARK: The board

    /// The game's own 3D board turning slowly in the light; it sinks back and dims as the page
    /// comes up over it.
    private func spinningBoard(height: CGFloat, lift: CGFloat) -> some View {
        let upNext: HomeUpNext = stage.upNext
        return ZStack {
            if SculptedAssets.shared.isLoaded {
                HomeStageBoard(stage: boardStage, look: SculptedLook.clay, pieces: boardPieces,
                               black: stage.masterpiece?.flipped ?? (upNext.playerColor == .black),
                               // No rival light over it: its warm pool washed out the middle of
                               // the board (Alex, 2026-11-07). The clay board keeps its own even light.
                               light: nil,
                               leaning: upNext.inProgress && upNext.yourMove, plinth: nil,
                               still: animationsPaused, dive: boardDive,
                               // Far enough back that the turning board's corners never reach
                               // the view's edge: nothing cuts it off (Alex, 2026-11-08).
                               pullBack: 5)
                    .id(SculptedLook.clay.name)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .scaleEffect(1 - 0.12 * lift, anchor: .top)
        .opacity(1 - 0.55 * Double(lift))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            (Text("Beauty ")
                .font(.custom(GildedKnightOpening.titleFont, size: 25))
             + Text("of ")
                .font(.custom(GildedKnightOpening.titleItalicFont, size: 23))
                .foregroundColor(palette.goldInk)
             + Text("Chess")
                .font(.custom(GildedKnightOpening.titleFont, size: 25)))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            // Your numbers sit at the top right, in place of the music and crown buttons
            // (Alex, 2026-11-07); Home music is in Settings > Sound & feel.
            numbers
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) {
            // A slight gold underline, fading at both ends.
            LinearGradient(colors: [palette.gold.opacity(0), palette.gold.opacity(0.8), palette.gold.opacity(0)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
                .padding(.horizontal, 20)
        }
    }

    // MARK: The page

    /// The page that slides up over the board: your games first, then a slim line of numbers,
    /// then today's things as long rows, led by your finest move of the week.
    private var page: some View {
        let shape = UnevenRoundedRectangle(cornerRadii: .init(topLeading: 34, bottomLeading: 0,
                                                              bottomTrailing: 0, topTrailing: 34),
                                           style: .continuous)
        let pageSpace: String = Self.pageSpace
        return VStack(spacing: 0) {
            Capsule()
                .fill(palette.ink3)
                .frame(width: 38, height: 4)
                .padding(.top, 10)
            // When games with people are under way, they stand at the top of the sheet as glass
            // pedestals (Alex picked F, 2026-12-12), with Play a friend as the dashed Invite case
            // at the end of the row. The shelf keeps its own margins. With zero active games, the
            // slim Play a friend row stands alone.
            let hasPeopleGames = !HomeAuroraGamesShelf.shown(info.games).isEmpty
            if hasPeopleGames {
                HomeAuroraGamesShelf(games: info.games, people: info.people, palette: palette,
                                     still: animationsPaused, open: actions.open, invite: actions.friend)
                    .staggeredEntrance(shown: sectionsEntered, index: 0, reduceMotion: reduceMotion)
            } else if let friend = actions.friend {
                HomeAuroraFriendRow(people: info.people, palette: palette, open: friend,
                                    challenge: actions.challengeFriend)
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .staggeredEntrance(shown: sectionsEntered, index: 0, reduceMotion: reduceMotion)
            }
            // The heading reads "Rivals", once "Next game" (Alex, 2026-12-18). The Face a rival
            // coins are gone: the rival you're on stands big in the Rivals card instead (Alex,
            // 2026-11-08). No All rivals link in the corner (Alex,
            // 2026-11-10): the card swipes through them, and Rivals is in Rooms.
            HomeAuroraSection(title: "Rivals", palette: palette)
                .staggeredEntrance(shown: sectionsEntered, index: 1, reduceMotion: reduceMotion)
            gameRow
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .named(pageSpace)).maxY.rounded()
                } action: { nextGameBottom = $0 }
                .staggeredEntrance(shown: sectionsEntered, index: 1, reduceMotion: reduceMotion)
            ribbon
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .staggeredEntrance(shown: sectionsEntered, index: 1, reduceMotion: reduceMotion)
            // The army's introduction, until its film has been watched once (Alex, 2026-12-10).
            if ArmyExplainer.showsHomeCard(seen: armyFilmSeen) {
                HomeAuroraArmyIntro(palette: palette) { watchingArmyFilm = true }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .staggeredEntrance(shown: sectionsEntered, index: 2, reduceMotion: reduceMotion)
            }
            // Your Chess DNA stands right under Next game, framed in gold (Alex picked "Lift",
            // 2026-12-13: "I want DNA to stand out more"). Puzzles and Today's Move open from the
            // Play vine; Training and Your army are the gold ribbon above.
            if let dna = info.dna {
                HomeAuroraSection(title: "Your Chess DNA", palette: palette,
                                  note: dna.gamesRead > 0 ? ChessDNAView.basis(dna) : nil)
                    .staggeredEntrance(shown: sectionsEntered, index: 2, reduceMotion: reduceMotion)
                HomeAuroraDNA(dna: dna, palette: palette, action: actions.chessDNA)
                    .padding(.horizontal, 16)
                    .staggeredEntrance(shown: sectionsEntered, index: 2, reduceMotion: reduceMotion)
            }
            // For today is gone (Alex, 2026-12-14: "This is on the vines, so it doesn't need to be
            // on there"): Today's Move opens from its door on the Play vine, which wears a
            // glowing dot until the day's Move is played.
            // The page ends there: no carved sign-off under it (Alex, 2026-11-27: "Let's delete
            // these"), only as much room as the bottom bar and the fade above it need, so the
            // last card can be pulled clear of both even when the bar is showing (Alex,
            // 2026-12-14: "Go back to more room on the bottom"; a 32 pt margin left the Weapon
            // and Leak boxes under the bar).
        }
        // A part that arrives after the page (the first read of your games, a friend's move)
        // eases in and the rest makes room, instead of the page jumping.
        .animation(.snappy(duration: 0.3), value: info.dna != nil)
        .animation(.snappy(duration: 0.3), value: armyFilmSeen)
        // When the film ends or is skipped, the army page opens: "Every piece remembers" is where
        // the film points (Alex, 2026-12-14: "After you hit skip... it should bring you to the
        // your army page"). The film is marked seen first, so the page doesn't play it again.
        .fullScreenCover(isPresented: $watchingArmyFilm, onDismiss: actions.army) {
            ArmyFilmView { watchingArmyFilm = false }
        }
        .animation(.snappy(duration: 0.3), value: !HomeAuroraGamesShelf.shown(info.games).isEmpty)
        .padding(.bottom, 120)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            // The page's cream runs on past its end, under the home bar and the bounce at the
            // bottom, so no band of the room shows below the last card.
            palette.sheet
                .frame(height: 600)
                .offset(y: 600)
                .allowsHitTesting(false)
        }
        .background {
            shape.fill(palette.sheet)
                .overlay(alignment: .top) {
                    // A fine gold edge along the top of the page.
                    shape.strokeBorder(LinearGradient(colors: [palette.gold.opacity(0.9), palette.gold.opacity(0)],
                                                      startPoint: .top, endPoint: .center), lineWidth: 1.25)
                }
                .shadow(color: .black.opacity(palette.dark ? 0.5 : 0.1), radius: 30, y: -10)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    /// Your games as wide cards, the next one peeking in at the right.
    @ViewBuilder
    private var gameRow: some View {
        let all: [HomeAuroraGameCard] = cards
        if all.count == 1, let only = all.first, let upNext = only.upNext, !upNext.inProgress {
            // The next game: swipe sideways through every rival (Alex, 2026-11-08: "I should
            // be able to swipe thru the cards").
            rivalPager(only, upNext: upNext)
        } else if all.count == 1, let only = all.first {
            // One card sits on the page like your finest move below it, edge to edge with the
            // same margins (Alex, 2026-11-08: "the same size in length as the one below").
            tile(only)
                .padding(.horizontal, 16)
        } else {
            swipeRow(all)
        }
    }

    private func swipeRow(_ all: [HomeAuroraGameCard]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 12) {
                ForEach(all) { card in
                    tile(card)
                        .containerRelativeFrame(.horizontal) { width, _ in
                            all.count > 1 ? width - 72 : width - 32
                        }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .contentMargins(.horizontal, 16, for: .scrollContent)
    }

    /// Every rival, one card each, starting on the one up next. The card stays the width of the
    /// page; the next one waits just off the edge and glides in as you swipe. Fine gold dashes
    /// under it say where you are. Play starts the rival in front; a locked one says who to
    /// beat first.
    private func rivalPager(_ card: HomeAuroraGameCard, upNext: HomeUpNext) -> some View {
        let ladder = RivalLadder.live()
        let levels: [MatchController.Level] = MatchController.Level.allCases
        let shown: MatchController.Level = rivalShown ?? upNext.level
        // The dashes follow the card really in front, not the one the pager was asked for.
        let front: MatchController.Level = rivalFront ?? shown
        let allowDepth = !reduceMotion
        return VStack(spacing: 12) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(levels) { level in
                            // The rival in front and the ones beside it, which show as you swipe.
                            rivalCard(level, card: card, upNext: upNext, ladder: ladder,
                                      weatherMoves: !animationsPaused && abs(level.rawValue - shown.rawValue) <= 1)
                                .containerRelativeFrame(.horizontal)
                                .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                    content
                                        .scaleEffect(!allowDepth || phase.isIdentity ? 1 : 0.955)
                                        .opacity(phase.isIdentity ? 1 : 0.80)
                                }
                                .id(level)
                        }
                    }
                    .scrollTargetLayout()
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView) } action: { row in
                        guard let index = HomeRivalPager.front(offset: -row.minX, contentWidth: row.width,
                                                               count: levels.count, spacing: 16)
                        else { return }
                        rivalStands(on: levels[index], wanted: upNext.level, proxy: proxy)
                    }
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .scrollPosition(id: Binding(get: { rivalShown ?? upNext.level }, set: { rivalShown = $0 }))
                // The tick follows the rival in front, so putting the pager in place below is silent.
                .sensoryFeedback(.selection, trigger: shown) { _, _ in hapticsOn }
                // A position handed over as the pager first appears is not always kept: the home
                // opened on the first rival, beaten or not, under dashes that pointed at the next
                // one. So the pager is put on the rival up next by hand, once it is laid out.
                .task { proxy.scrollTo(shown, anchor: .leading) }
            }
            HStack(spacing: 6) {
                ForEach(levels) { level in
                    Capsule()
                        .fill(level == front ? palette.gold : palette.gold.opacity(ladder.isOpen(level) ? 0.3 : 0.14))
                        .frame(width: level == front ? 16 : 5, height: 5)
                }
            }
            .animation(.snappy, value: front)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .onChange(of: upNext.level) { rivalShown = nil }
    }

    /// The pager has been laid out or scrolled, and `front` is the card in front. The dashes
    /// take it. As Home opens, a pager found on another card than the one `wanted` (the rival
    /// up next) is put there again, a few times at most; if it still will not go, the card in
    /// front is taken as the one shown, so the dashes, the weather and the card agree.
    private func rivalStands(on front: MatchController.Level, wanted: MatchController.Level,
                             proxy: ScrollViewProxy) {
        if rivalFront != front { rivalFront = front }
        guard !rivalPlaced else { return }
        if front == wanted {
            rivalPlaced = true
        } else if rivalPlaceTries < 3 {
            rivalPlaceTries += 1
            // Nothing has been swiped yet: the pager's own position says the rival up next again.
            rivalShown = nil
            DispatchQueue.main.async { proxy.scrollTo(wanted, anchor: .leading) }
        } else {
            rivalPlaced = true
            rivalShown = front
        }
    }

    private func rivalCard(_ level: MatchController.Level, card: HomeAuroraGameCard, upNext: HomeUpNext,
                           ladder: RivalLadder, weatherMoves: Bool) -> some View {
        let rival: Rival = level.rival
        let isOpen: Bool = ladder.isOpen(level)
        let lockedBy: Rival? = isOpen ? nil : MatchController.Level(rawValue: level.rawValue - 1)?.rival
        let status: String = {
            if level == upNext.level { return card.status }
            if !isOpen { return "Locked" }
            let place = "Rival \(level.place + 1) of \(MatchController.Level.allCases.count)"
            return ladder.beaten(rival) ? "\(place) · Beaten" : place
        }()
        return HomeAuroraNextRival(card: card, rival: rival, palette: palette, status: status, lockedBy: lockedBy,
                                   weatherMoves: weatherMoves,
                                   play: { level == upNext.level ? open(card) : actions.playRival(level) },
                                   change: { level == upNext.level ? actions.stage.change() : actions.options(level) },
                                   meet: { actions.rivals(level) })
    }

    /// The next game gets the rival's own card, like your finest move (Alex, 2026-11-08);
    /// your games keep their boards.
    @ViewBuilder
    private func tile(_ card: HomeAuroraGameCard) -> some View {
        if let upNext = card.upNext {
            HomeAuroraNextRival(card: card, rival: upNext.rival, palette: palette,
                                play: { open(card) }, change: actions.stage.change,
                                meet: { actions.rivals(upNext.level) })
        } else {
            HomeAuroraGameTile(card: card, palette: palette) { open(card) }
        }
    }

    /// Rating, rank and streak, small in the header: serif figures over fine caps, parted by
    /// gold hairlines. Each opens what it counts: the Rating opens the road to the throne, where
    /// that rating stands among the five rivals.
    private var numbers: some View {
        HStack(spacing: 0) {
            number(stage.rating.map { $0.formatted(.number) } ?? "New", label: "Rating", thumps: true, action: actions.road ?? actions.stage.you)
            hairline
            // Your training rank, Pawn to King. "Level" beside Rating read as the rival's level.
            number("\(stage.rankNumber)", label: "Rank", action: actions.stage.learn)
            hairline
            number("\(stage.day.streak)", label: "Streak", action: actions.stage.dailyMove)
        }
        .fixedSize()
    }

    private var hairline: some View {
        LinearGradient(colors: [palette.gold.opacity(0), palette.gold.opacity(0.55), palette.gold.opacity(0)],
                       startPoint: .top, endPoint: .bottom)
            .frame(width: 1, height: 26)
    }

    private func number(_ value: String, label: String, thumps: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(value)
                    .font(.system(size: 17, weight: .regular, design: .serif))
                    .foregroundStyle(palette.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                Text(label.uppercased())
                    .font(.app(size: 9, weight: .semibold))
                    .tracking(0.9)
                    .foregroundStyle(palette.goldInk)
                    .lineLimit(1)
            }
            .frame(minWidth: 44, minHeight: 44)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeStagePress(ticks: !thumps))
        .accessibilityLabel("\(label) \(value)")
    }

    /// Training and Your army as one slim gold ribbon under Next game (Alex picked C, 2026-12-13).
    /// Until the army's film has been watched, the Meet your army card stands just below and
    /// Training takes the whole ribbon, so the army never shows twice.
    private var ribbon: some View {
        let army: HomeAuroraRibbon.Army? = ArmyExplainer.showsHomeCard(seen: armyFilmSeen) ? nil : info.army
        return HomeAuroraRibbon(training: coachLine, army: army, palette: palette, train: {
            // With no session planned it opens Learn, which slides up as it does from the bar.
            if stage.plan != nil { markZoom(.session) }
            actions.stage.coach()
        }, openArmy: { markZoom(.army); actions.army() },
           help: ArmyExplainer.url == nil ? nil : { watchingArmyFilm = true })
        .homeZoomSource(.session)
    }

    private var coachLine: String {
        // Short enough for half the ribbon, beside Your army.
        if stage.trainedToday { return "Done for today" }
        guard let plan = stage.plan else { return "Keep learning" }
        return "\(plan.minutes) min with \(Coach.current.name)"
    }

    private func openKnightMenu() {
        // The vines grow from the knight where it sits with the bar all there, so a bar that has
        // slid away comes back first and the anchor stays put while the vines grow.
        if barHidden > 0 { withAnimation(Self.barSettle) { barHidden = 0 } }
        lockedKnightOrigin = restingKnightCenter ?? knightCenter
        // The note above the bar would lie over the Training door.
        actions.knightMenuOpened()
        withAnimation(.easeOut(duration: 0.18)) { knightMenuOpen = true }
    }

    private func closeKnightMenu() {
        lockedKnightOrigin = nil
        withAnimation(.easeOut(duration: 0.18)) { knightMenuOpen = false }
    }

    private func pickKnightDoor(_ door: HomeKnightDoor) {
        // Picking a door fades the menu away cleanly before launching.
        closeKnightMenu()
        switch door {
        case .training: actions.stage.coach()
        case .todaysMove: actions.stage.dailyMove()
        case .puzzles: actions.puzzles()
        case .friend: actions.friend?()
        }
    }

    private func diveAndRun(_ action: @escaping () -> Void) {
        guard !diving, !reduceMotion, !Welcome.isUnderTest, SculptedAssets.shared.isLoaded else {
            action()
            return
        }
        diving = true
        withAnimation(.easeInOut(duration: 0.36)) { boardDive = 1 }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(210))
            action()
            try? await Task.sleep(for: .milliseconds(450))
            boardDive = 0
            diving = false
        }
    }

    /// The game of the day, played from move 1 while Leo tells its story (Alex, 2026-11-28: the
    /// bare Analyze board it used to open didn't say what was going on).
    private func openMasterpiece() {
        if let game = stage.masterpiece?.game { actions.stage.famousGame(game) }
    }

    private func open(_ card: HomeAuroraGameCard) {
        switch card.kind {
        case .game:
            if let game = card.game { actions.open(game) }
        case .next:
            if card.upNext?.inProgress == true {
                diveAndRun(actions.stage.play)
            } else {
                actions.stage.play()
            }
        case .today:
            actions.stage.dailyMove()
        case .masterpiece:
            openMasterpiece()
        }
    }
}

/// One of your games as a wide card: its board on the left, who and where on the right.
struct HomeAuroraGameTile: View {
    let card: HomeAuroraGameCard
    let palette: HomeAuroraPalette
    /// The next game's card offers Change beside Play: it opens the New Game sheet, for your
    /// side, clock and rival (Alex, 2026-11-08). Nil on every other card.
    var change: (() -> Void)? = nil
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Button(action: action) {
            HStack(spacing: 14) {
                HomeAuroraBoard(fen: card.fen, flipped: card.flipped, lit: card.yourMove)
                    .frame(width: 104, height: 104)
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(card.yourMove ? palette.teal : palette.ink3)
                            .frame(width: 6, height: 6)
                        Text(card.status.uppercased())
                            .font(.app(size: 10.5, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(card.yourMove ? palette.teal : palette.ink2)
                    }
                    Text(card.title)
                        .font(.system(size: 21, weight: .regular, design: .serif))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    tagLine
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        Text(card.button)
                            .font(.app(size: 13, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(card.yourMove ? Color(hex: 0x2A1E0F) : palette.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background {
                        if card.yourMove {
                            Capsule().fill(HomeAuroraPalette.goldButton)
                        } else {
                            Capsule().strokeBorder(palette.line, lineWidth: 1)
                        }
                    }
                }
                // The words take all the room beside the board. (A spacer after them cost its
                // own gap, and "Make your move" was cut to "Make your m…".)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .frame(height: 128)
            .auroraCard(shape, palette: palette, lit: card.yourMove)
        }
        .buttonStyle(HomeStagePress())
        .accessibilityElement(children: .combine)
        .overlay(alignment: .bottomTrailing) {
            // On the same line as Play, at the card's right edge.
            if let change {
                Button(action: change) {
                    Text("Change")
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(palette.goldInk)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().strokeBorder(palette.gold.opacity(0.45), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(HomeStagePress())
                .padding(12)
                .accessibilityLabel("Change the next game")
                .accessibilityHint("Pick your side, clock and rival")
            }
        }
    }
}

extension HomeAuroraGameTile {
    /// Who, the clock and your side on one line. When the line runs out of room your side goes
    /// first, since the board beside it already shows it, rather than the line ending "You'…".
    private var tagLine: some View {
        let all: String = card.tags.joined(separator: " · ")
        let short: String = card.tags.count > 1 ? card.tags.dropLast().joined(separator: " · ") : all
        return ViewThatFits(in: .horizontal) {
            Text(all)
            Text(short)
        }
        .font(.app(size: 12.5))
        .foregroundStyle(palette.ink2)
        .lineLimit(1)
    }
}

/// The next game, dressed like your finest move (Alex, 2026-11-08: "Change the Rival to look
/// like this, use the main pic for the rival, get rid of the coin"): the rival's own picture,
/// the still from its welcome film, in a gold frame on the left; small gold caps, the rival's
/// name in serif, the match in grey, and Play and Options as gold pills. The picture opens the
/// rival in the hall, where its film plays.
struct HomeAuroraNextRival: View {
    let card: HomeAuroraGameCard
    let rival: Rival
    let palette: HomeAuroraPalette
    /// The gold caps over the name; the card's own ("Up next") when nil.
    var status: String? = nil
    /// Set when this rival is still locked: the one to beat first.
    var lockedBy: Rival? = nil
    /// False for a card swiped out of sight, whose weather then holds still.
    var weatherMoves: Bool = true
    let play: () -> Void
    let change: () -> Void
    let meet: () -> Void
    /// The game against this rival is under way: the pill picks it up, and says so aloud too
    /// (VoiceOver read "Play" under a pill that said Resume).
    private var resumes: Bool { card.upNext?.inProgress == true }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        HStack(spacing: 14) {
            Button(action: meet) {
                HomeRivalFrame(rival: rival, side: 112, weatherMoves: weatherMoves)
                    .saturation(lockedBy == nil ? 1 : 0.15)
                    .opacity(lockedBy == nil ? 1 : 0.75)
                    .overlay {
                        if lockedBy != nil {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Color(hex: 0xF3D99A))
                                .shadow(color: .black.opacity(0.6), radius: 6)
                        }
                    }
            }
            .buttonStyle(HomeStagePress())
            .accessibilityLabel(rival.name)
            .accessibilityHint("Opens \(rival.name) in the rivals' hall")
            VStack(alignment: .leading, spacing: 4) {
                Text((status ?? card.status).uppercased())
                    .font(.app(size: 10, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(palette.goldInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(rival.name)
                    .font(.system(size: 26, weight: .regular, design: .serif))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(.app(size: 12.5))
                    .foregroundStyle(palette.ink2)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if let lockedBy {
                        // Who opens it, in place of Play; the picture still opens the hall.
                        pill(RivalLadder.lockWords(after: lockedBy, beat: lockedBy.shortName), symbol: "lock.fill")
                            .opacity(0.7)
                            .accessibilityLabel("Locked. \(RivalLadder.lockWords(after: lockedBy, beat: lockedBy.name))")
                    } else {
                        Button(action: play) {
                            pill(resumes ? "Resume" : "Play", symbol: "play.fill", main: true)
                        }
                            .buttonStyle(HomeStagePress())
                            .accessibilityLabel(resumes ? "Resume your game against \(rival.name)" : "Play \(rival.name)")
                        Button(action: change) { pill("Options", symbol: "slider.horizontal.3") }
                            .buttonStyle(HomeStagePress())
                            .accessibilityLabel("Change the next game")
                            .accessibilityHint("Pick your side, clock and rival")
                    }
                }
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background {
            if palette.dark {
                ObsidianHeroSurface(shape: shape, spotlight: palette.gold)
            }
        }
        // Dark uses ObsidianHeroSurface directly; light & middle keep warm stone/porcelain glow.
        .auroraCard(shape, palette: palette, glow: palette.dark ? nil : palette.gold,
                    fill: palette.dark ? 0 : 1)
    }

    /// "1000 · No clock · You're White".
    private var detail: String {
        ([rival.eloLabel] + card.tags).joined(separator: " · ")
    }

    /// `main`: the card's one action, solid gold so it leads the eye.
    private func pill(_ title: String, symbol: String, main solid: Bool = false) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .bold))
            Text(title)
                .font(.app(size: 12, weight: .bold))
                // "Beat Berserker or reach 2000" stays on its one line in the 28 pt capsule.
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(solid ? Polish.onMetal : palette.goldInk)
        .padding(.horizontal, solid ? 13 : 11)
        .frame(height: 28)
        .background {
            if solid {
                PolishedFill(shape: Capsule())
            }
        }
        .overlay { if !solid { Capsule().strokeBorder(palette.gold.opacity(0.7), lineWidth: 1) } }
        // 44 pt tall to the touch, the pill itself still 28: the room above and below it counts
        // as the pill. No wider, since the pills sit 8 pt apart.
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .padding(.vertical, -8)
    }
}

/// A rival's own picture, the still from its welcome film, cut square on its face and set in
/// the same gold frame as your finest move.
struct HomeRivalFrame: View {
    let rival: Rival
    let side: CGFloat
    /// The weather behind the rival moves (HomeRivalWeather); a card out of sight holds still.
    var weatherMoves: Bool = true
    /// Tests stop the weather at a moment of their choosing.
    var weatherTime: Double? = nil

    /// The stills, read once each.
    @MainActor private static var stills: [String: UIImage] = [:]

    @MainActor
    private var still: UIImage? {
        if let cached = Self.stills[rival.slug] { return cached }
        let image = RivalFilm.of(rival.level).cardImage
        Self.stills[rival.slug] = image
        return image
    }

    /// Where the square starts down the 9:16 still, so it sits on the rider's face: the Ashen
    /// King sits low on his throne under the dragon; the Apprentice's hood starts a little lower than a rider's.
    private var top: CGFloat {
        switch rival.level {
        case .grandmaster: return 0.2
        case .novice: return 0.12
        default: return 0.07
        }
    }

    var body: some View {
        let pad: CGFloat = side * 0.055
        let inner: CGFloat = side - 2 * pad
        Group {
            if let still {
                Image(uiImage: still)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: inner, height: inner * 16 / 9)
                    .offset(y: -top * inner * 16 / 9)
                    .frame(width: inner, height: inner, alignment: .top)
                    .clipped()
                    // Leaves, snow, rain, embers or lightning, behind the rival (Alex, 2026-11-28).
                    .overlay {
                        HomeRivalWeather(rival: rival, side: inner, top: top, moves: weatherMoves, at: weatherTime)
                    }
            } else {
                Image(rival.portraitName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: inner, height: inner)
                    .clipped()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .padding(pad)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(LinearGradient(stops: [.init(color: Color(hex: 0xF3D99A), location: 0),
                                             .init(color: Color(hex: 0x9C6B2C), location: 0.45),
                                             .init(color: Color(hex: 0xE9C47C), location: 0.7),
                                             .init(color: Color(hex: 0x7E5520), location: 1)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .shadow(color: .black.opacity(0.45), radius: 12, y: 8)
        .accessibilityHidden(true)
    }
}

/// A long row for one of today's things: a thin color edge, small caps, a serif title, a line,
/// and a picture at the right. As a tile (half the width, two by two), the picture sits on top.
struct HomeAuroraRow<Picture: View>: View {
    let eyebrow: String
    let title: String
    let detail: String
    let accent: Color
    /// The eyebrow's own ink, where it differs from the accent that tints the card's glow and
    /// edge: a gold row writes in `goldInk`, which is deeper than its gold on the light page.
    var eyebrowInk: Color? = nil
    let palette: HomeAuroraPalette
    var tile: Bool = false
    let action: () -> Void
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: action) {
            Group {
                if tile {
                    tileBody
                } else {
                    rowBody
                }
            }
            // Each of today's things glows faintly in its own jewel's color.
            .auroraCard(shape, palette: palette, glow: accent)
            .contentShape(shape)
        }
        .buttonStyle(HomeStagePress())
        .accessibilityElement(children: .combine)
    }

    private var rowBody: some View {
        HStack(spacing: 14) {
            Capsule()
                .fill(LinearGradient(colors: [accent, accent.opacity(0.2)], startPoint: .top, endPoint: .bottom))
                .frame(width: 3.5)
                .padding(.vertical, 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(eyebrow.uppercased())
                    .font(.app(size: 10.5, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(eyebrowInk ?? accent)
                Text(title)
                    .font(.system(size: 19, weight: .regular, design: .serif))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(detail)
                    .font(.app(size: 12.5))
                    .foregroundStyle(palette.ink2)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            picture()
                .frame(width: 64, height: 64)
        }
        .padding(.vertical, 12)
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity)
    }

    private var tileBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            picture()
                .frame(width: 56, height: 56)
                .padding(.bottom, 14)
            Spacer(minLength: 0)
            Text(eyebrow.uppercased())
                .font(.app(size: 9.5, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(eyebrowInk ?? accent)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.system(size: 17, weight: .regular, design: .serif))
                .foregroundStyle(palette.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            Text(detail)
                .font(.app(size: 12))
                .foregroundStyle(palette.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.top, 3)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Your Chess DNA on Home (Alex, 2026-11-09), dressed like the rows for today: a white card with
/// a thin gold edge, your style in serif with its portrait, a gold emblem at the right, then the
/// four habits as fine gold bars and your weapon and leak. A tap opens the Chess DNA page. Until
/// enough games are read to name a style, it says how many more Coach Leo needs.
struct HomeAuroraDNA: View {
    let dna: ChessDNA
    let palette: HomeAuroraPalette
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                header
                if dna.hasStyle {
                    bars
                }
                if dna.weapon != nil || dna.leak != nil {
                    DNAChipPair {
                        if let weapon = dna.weapon {
                            chip("Weapon", weapon.title, symbol: weapon.symbol, tint: palette.weapon)
                        }
                        if let leak = dna.leak {
                            chip("Leak", leak.headline, symbol: leak.area.symbol, tint: palette.leak)
                        }
                    }
                }
            }
            .padding(.vertical, 16)
            .padding(.leading, 14)
            .padding(.trailing, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            // A soft gold light around the card, under everything, so it reads first on Home.
            .background {
                shape.fill(palette.card)
                    .shadow(color: palette.gold.opacity(palette.dark ? 0.24 : 0.14), radius: 18)
                    .allowsHitTesting(false)
            }
            .auroraCard(shape, palette: palette, glow: palette.gold)
            // Framed in gold (Alex picked "Lift", 2026-12-13: "I want DNA to stand out more"):
            // a gold edge on the card and a fine second line just outside it.
            .overlay {
                shape.strokeBorder(HomeAuroraJewel.gold, lineWidth: 1.2)
                    .opacity(0.9)
                    .allowsHitTesting(false)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 27, style: .continuous)
                    .strokeBorder(palette.gold.opacity(0.32), lineWidth: 0.75)
                    .padding(-5)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
        }
        .buttonStyle(HomeStagePress())
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens your Chess DNA")
        .accessibilityIdentifier("home.chessDNA")
    }

    private var header: some View {
        HStack(spacing: 14) {
            Capsule()
                .fill(LinearGradient(colors: [palette.gold, palette.gold.opacity(0.2)], startPoint: .top, endPoint: .bottom))
                .frame(width: 3.5)
                .padding(.vertical, 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(dna.hasStyle ? "YOUR STYLE" : "STILL READING YOU")
                    .font(.app(size: 10.5, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(palette.goldInk)
                // The style's name carved in gold, like Home's own title.
                if let style = dna.style {
                    Text(style.title)
                        .font(.custom("Cinzel-Bold", size: 20, relativeTo: .title3))
                        .foregroundStyle(palette.dark ? AnyShapeStyle(HomeAuroraJewel.gold) : AnyShapeStyle(palette.goldInk))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Text("Your style, named")
                        .font(.system(size: 19, weight: .regular, design: .serif))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Text(detail)
                    .font(.app(size: 12.5))
                    .foregroundStyle(palette.ink2)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            // A bigger stone with its own glow.
            HomeAuroraJewel(style: dna.style)
                .frame(width: 80, height: 80)
                .shadow(color: palette.gold.opacity(palette.dark ? 0.45 : 0.25), radius: 12)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var detail: String {
        if let style = dna.style { return style.portrait }
        return "\(dna.styleWait) and \(Coach.current.name) will read how you play."
    }

    /// The four habits two by two, each a fine gold line with a dot where you sit.
    private var bars: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)],
                  alignment: .leading, spacing: 12) {
            ForEach(dna.traits) { trait in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(trait.kind.title)
                            .font(.app(size: 12.5, weight: .medium))
                            .foregroundStyle(palette.ink)
                        Spacer(minLength: 4)
                        Text(trait.word)
                            .font(.app(size: 11, weight: .semibold))
                            .foregroundStyle(trait.value == nil ? palette.ink3 : palette.goldInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    track(trait.value)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(trait.kind.title): \(trait.word)")
            }
        }
        .padding(.leading, 17)
    }

    private func track(_ value: Double?) -> some View {
        GeometryReader { geo in
            let dot: CGFloat = 8
            let x: CGFloat = (geo.size.width - dot) * CGFloat(value ?? 0.5)
            ZStack(alignment: .leading) {
                Capsule().fill(palette.ink.opacity(0.12)).frame(height: 3)
                Capsule().fill(palette.gold.opacity(0.85)).frame(width: x + dot / 2, height: 3)
                    .opacity(value == nil ? 0 : 1)
                Circle().fill(palette.gold).frame(width: dot, height: dot)
                    .shadow(color: palette.gold.opacity(0.6), radius: 4)
                    .offset(x: x)
                    .opacity(value == nil ? 0.25 : 1)
            }
            .frame(height: dot)
        }
        .frame(height: 8)
    }

    private func chip(_ label: String, _ title: String, symbol: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 16)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(label.uppercased())
                    .font(.app(size: 9.5, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.app(size: 13, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        // Both chips one size, however many lines each one's words take.
        .dnaChipFrame()
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(tint.opacity(palette.dark ? 0.17 : 0.1)))
        // The chip's own jewel on its edge.
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(tint.opacity(0.35), lineWidth: 1))
    }
}

/// "Beauty of Chess" carved into the marble under the board in Cinzel Decorative Bold (Alex,
/// 2026-11-07, option 3). The letters are cut into the stone itself: each groove darkens the
/// marble under it (multiply) instead of covering it, so the slab's veins run on through the
/// letters as they would in a real inscription (Alex: "the lines would be inside the letters").
/// An inner shadow under each top edge, a faint shadowed wall above and a lit lower lip give
/// the cut its depth; "of" is gold leaf laid in the same cut.
/// On dark marble a darkened groove went black on black and the name vanished (Alex,
/// 2026-11-10, "Can't see the beauty of chess"), so there the cut is filled with pale
/// limestone instead (option B): the fill screens onto the slab, lightening it, and the veins
/// still run through the letters, brighter than the stone around them. "of" stays gold.
/// Cinzel Decorative's lowercase h carries a swash crossbar that read as broken, so the H is
/// plain Cinzel's.
struct HomeAuroraCarving: View {
    let palette: HomeAuroraPalette
    /// How much shows, 0 to 1. Applied to each layer, not the whole: an opacity on the group
    /// would flatten it and the grooves would stop multiplying with the marble.
    var reveal: Double = 1

    /// Cinzel Decorative Bold and Cinzel Bold (both SIL OFL), bundled in Home/Fonts.
    static let fontName = "CinzelDecorative-Bold"
    static let plainFontName = "Cinzel-Bold"

    private static let size: CGFloat = 33
    private var font: Font { .custom(Self.fontName, size: Self.size, relativeTo: .largeTitle) }
    private var plain: Font { .custom(Self.plainFontName, size: Self.size, relativeTo: .largeTitle) }

    /// The floor of each groove: on light marble a warm grey that darkens the stone (multiply),
    /// on dark marble pale limestone that lightens it (screen). Gold for "of".
    private var stone: Color { palette.dark ? Color(hex: 0xC9C0B2) : Color(hex: 0xDCD2C2) }
    private var gold: Color { palette.dark ? Color(hex: 0xD9A856) : Color(hex: 0xD9A24A) }
    private var floorBlend: BlendMode { palette.dark ? .screen : .multiply }

    /// Whether both Cinzels are there to draw with. When iOS can't hand them over (Alex's phone,
    /// 2026-12-05: every custom face fell back to the system's sans), the plain-Cinzel capital H
    /// becomes a full-height sans H and the name reads "Beauty of CHess", so then it's spelled plainly.
    static var cinzelLoaded: Bool {
        UIFont(name: fontName, size: 12) != nil && UIFont(name: plainFontName, size: 12) != nil
    }

    private func words(_ body: AnyShapeStyle, of: AnyShapeStyle) -> Text {
        let chess: Text = Self.cinzelLoaded
            ? Text(" C").font(font).foregroundStyle(body)
                + Text("H").font(plain).foregroundStyle(body)
                + Text("ess").font(font).foregroundStyle(body)
            : Text(" Chess").font(font).foregroundStyle(body)
        return Text("Beauty ").font(font).foregroundStyle(body)
            + Text("of").font(font).foregroundStyle(of)
            + chess
    }

    private func words(_ style: some ShapeStyle) -> Text {
        words(AnyShapeStyle(style), of: AnyShapeStyle(style))
    }

    private func cut(_ color: Color) -> AnyShapeStyle {
        AnyShapeStyle(color
            .shadow(.inner(color: .black.opacity(palette.dark ? 0.55 : 0.3), radius: 1.4, x: 0, y: 1.6)))
    }

    var body: some View {
        ZStack {
            // The lit lower lip of each cut.
            words(Color.white.opacity(palette.dark ? 0.16 : 0.9))
                .offset(y: 1.2)
                .opacity(reveal)
            // The shadowed upper wall, just above.
            words(Color(hex: 0x3C2D19).opacity(palette.dark ? 0.35 : 0.18))
                .offset(y: -0.7)
                .opacity(reveal)
                .blendMode(.multiply)
            // The floor of the cut: it tints the marble, veins and all.
            words(cut(stone), of: cut(gold))
                .opacity(reveal)
                .blendMode(floorBlend)
        }
        .tracking(1.5)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 20)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A square of color with one of the app's glyphs, for a row without a board.
struct HomeAuroraEmblem: View {
    let glyph: String
    let fill: LinearGradient

    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(fill)
            .overlay {
                Glyph(name: glyph, size: 30, weight: .bold)
                    .foregroundStyle(Color.white)
            }
            .accessibilityHidden(true)
    }
}

/// A fine gold drawing on a deep jewel tile with a thin gold edge (Alex, 2026-11-10: "more
/// elegant with color", picked Jewel and gold). Puzzles is amethyst, Coach Leo jade, and each
/// Chess DNA style has its own stone.
struct HomeAuroraJewel: View {
    enum Stone {
        case amethyst, jade, ruby, sapphire, emerald, amber, slate, violet

        /// Top-left to bottom-right.
        var colors: [Color] {
            switch self {
            case .amethyst: return [Color(hex: 0x5B3FB8), Color(hex: 0x2E1F6E)]
            // All eight sit at one depth, so the gold drawing stands as clearly on amber and
            // jade as on amethyst and ruby.
            case .jade: return [Color(hex: 0x1B7266), Color(hex: 0x043935)]
            case .ruby: return [Color(hex: 0xB3283B), Color(hex: 0x5E0F1C)]
            case .sapphire: return [Color(hex: 0x2B5FB8), Color(hex: 0x13306B)]
            case .emerald: return [Color(hex: 0x1B7546), Color(hex: 0x043B20)]
            case .amber: return [Color(hex: 0xA25C0C), Color(hex: 0x4E2203)]
            case .slate: return [Color(hex: 0x495C78), Color(hex: 0x1E293B)]
            case .violet: return [Color(hex: 0x8F3A93), Color(hex: 0x47134C)]
            }
        }
    }

    let glyph: String
    let stone: Stone

    init(glyph: String, stone: Stone) {
        self.glyph = glyph
        self.stone = stone
    }

    /// The emblem for a Chess DNA style; before the style is read, the compass on amber.
    init(style: ChessDNA.Style?) {
        switch style {
        case .attacker: self.init(glyph: Glyphs.fineAttacker, stone: .ruby)
        case .tactician: self.init(glyph: Glyphs.fineTactician, stone: .sapphire)
        case .counterpuncher: self.init(glyph: Glyphs.fineCounterpuncher, stone: .emerald)
        case .grinder: self.init(glyph: Glyphs.fineGrinder, stone: .amber)
        case .builder: self.init(glyph: Glyphs.fineBuilder, stone: .slate)
        case .allRounder: self.init(glyph: Glyphs.fineAllRounder, stone: .violet)
        case nil: self.init(glyph: Glyphs.fineAllRounder, stone: .amber)
        }
    }

    static let gold = LinearGradient(colors: [Color(hex: 0xF7E2A8), Color(hex: 0xD9AE5C), Color(hex: 0xB07E35)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            // The corner is one cut at every size; the inner thread's corner is that less its own
            // inset, so it runs parallel to the edge all the way round.
            let tile = RoundedRectangle(cornerRadius: 16, style: .continuous)
            tile
                .fill(LinearGradient(colors: stone.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    // A soft sheen from the top left, like light on a cut stone.
                    tile.fill(RadialGradient(colors: [.white.opacity(0.22), .white.opacity(0)],
                                             center: UnitPoint(x: 0.3, y: 0.2), startRadius: 0,
                                             endRadius: side * 0.7))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: max(4, 16 - side * 0.055), style: .continuous)
                        .strokeBorder(AnyShapeStyle(Self.gold).opacity(0.9), lineWidth: 0.75)
                        .padding(side * 0.055)
                }
                .overlay {
                    Glyph(name: glyph, size: side * 0.5625)
                        .foregroundStyle(Self.gold)
                }
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

/// One board in the swipe row, and the words around it while it's in front.
struct HomeAuroraGameCard: Identifiable, Equatable {
    enum Kind: Equatable {
        case game, next, today, masterpiece
    }

    let id: String
    var kind: Kind = .game
    let game: HomeCurrentGame?
    let title: String
    let fen: String?
    let flipped: Bool
    let yourMove: Bool
    let eyebrow: String
    /// "Your move", "Their move", "Up next".
    let status: String
    let headline: String
    let headlineEnd: String
    let button: String
    let tags: [String]
    /// The next game, whose rival shows big in place of the board.
    var upNext: HomeUpNext? = nil
    var rival: Rival? { upNext?.rival }

    init(_ game: HomeCurrentGame) {
        let name: String = game.title.hasPrefix("vs ") ? String(game.title.dropFirst(3)) : game.title
        let parts: [String] = game.detail.components(separatedBy: " · ")
        id = game.id
        self.game = game
        title = game.title
        fen = game.fen
        flipped = game.flipped
        yourMove = game.isYourMove
        eyebrow = parts.last.map { "\(game.status.words) · \($0)" } ?? game.status.words
        status = game.status.words
        switch game.status {
        case .yourMove:
            headline = "\(name) is waiting\nfor "
            headlineEnd = "you"
            button = "Make your move"
        case .theirMove:
            headline = "\(name) is "
            headlineEnd = "thinking"
            button = "See the game"
        case .waiting:
            headline = "Waiting for "
            headlineEnd = "\(name)"
            button = "See the game"
        }
        var shown: [String] = Array(parts.dropLast())
        shown.append(game.flipped ? "You're Black" : "You're White")
        tags = shown
    }

    private init(next upNext: HomeUpNext, fen: String) {
        id = "next"
        kind = .next
        game = nil
        title = "Play \(upNext.rival.name)"
        self.fen = fen
        flipped = upNext.playerColor == .black
        yourMove = false
        eyebrow = "Your next game"
        // A game against this rival is under way: the card picks it up (its board is under
        // For today with your other games).
        status = upNext.inProgress ? "Playing now" : "Up next"
        headline = "\(upNext.rival.name) is ready\nwhen "
        headlineEnd = "you are"
        // The title names the rival; the button just plays, with Change beside it.
        button = "Play"
        tags = [upNext.timeControl.isTimed ? upNext.timeControl.name : "No clock",
                upNext.playerColor == .black ? "You're Black" : "You're White"]
        self.upNext = upNext
    }

    static func next(_ upNext: HomeUpNext, fen: String) -> HomeAuroraGameCard {
        HomeAuroraGameCard(next: upNext, fen: fen)
    }

    private init(id: String, kind: Kind, title: String, status: String, fen: String?, flipped: Bool,
                 button: String, tags: [String]) {
        self.id = id
        self.kind = kind
        game = nil
        self.title = title
        self.fen = fen
        self.flipped = flipped
        yourMove = false
        eyebrow = status
        self.status = status
        headline = title
        headlineEnd = ""
        self.button = button
        self.tags = tags
    }

    /// Today's Move, after your games in the swipe row.
    static func today(_ day: HomeDailyState, fen: String?, solver: Piece.Color?) -> HomeAuroraGameCard {
        let side: String = solver == .black ? "Black" : "White"
        let title: String = day.found ? "Found it" : "\(side) to play and win"
        var tags: [String] = []
        if !day.difficulty.isEmpty { tags.append(day.difficulty) }
        if day.streak > 0 { tags.append("\(day.streak)-day streak") }
        return HomeAuroraGameCard(id: "today", kind: .today, title: title, status: "Move of the day", fen: fen,
                                  flipped: solver == .black, button: day.played ? "See it again" : "Solve",
                                  tags: tags.isEmpty ? ["The same for everyone"] : tags)
    }

    /// The game of the day: a famous finish.
    static func masterpiece(_ masterpiece: HomeMasterpiece) -> HomeAuroraGameCard {
        HomeAuroraGameCard(id: "masterpiece", kind: .masterpiece, title: masterpiece.title,
                           status: "Game of the day", fen: masterpiece.frames.first, flipped: masterpiece.flipped,
                           button: "Watch it", tags: [masterpiece.players])
    }
}

// MARK: - The board

/// A position on the Gilded board with the app's flat cut-out pieces, each with its soft
/// shadow: the same pieces as the game's Flat view, clean and sharp at any size.
struct HomeAuroraBoard: View {
    let fen: String?
    let flipped: Bool
    /// Your move: a fine gold rim.
    let lit: Bool

    /// The board picture's frame, as a share of its side.
    private static let inset: CGFloat = 0.046
    private static let start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR"

    private struct Placed: Identifiable {
        let id: Int
        let letter: Character
        let column: Int
        let row: Int
    }

    private var placed: [Placed] {
        let placement: String = (fen ?? Self.start).split(separator: " ").first.map(String.init) ?? Self.start
        var out: [Placed] = []
        var row: Int = 0
        var column: Int = 0
        for ch in placement {
            if ch == "/" {
                row += 1
                column = 0
            } else if let skip = ch.wholeNumberValue {
                column += skip
            } else {
                let c: Int = flipped ? 7 - column : column
                let r: Int = flipped ? 7 - row : row
                out.append(Placed(id: out.count, letter: ch, column: c, row: r))
                column += 1
            }
        }
        return out
    }

    var body: some View {
        GeometryReader { geo in
            let side: CGFloat = min(geo.size.width, geo.size.height)
            let margin: CGFloat = side * Self.inset
            let square: CGFloat = (side - 2 * margin) / 8
            let pieces: [Placed] = placed
            ZStack(alignment: .topLeading) {
                Image("board-gilded")
                    .resizable()
                    .interpolation(.high)
                    .frame(width: side, height: side)
                ForEach(pieces) { piece in
                    Image(Self.shadowName(piece.letter))
                        .resizable()
                        .interpolation(.high)
                        .frame(width: square, height: square)
                        .opacity(0.32)
                        .offset(x: margin + CGFloat(piece.column) * square + square * 0.075,
                                y: margin + CGFloat(piece.row) * square + square * 0.1)
                }
                ForEach(pieces) { piece in
                    Image(Self.pictureName(piece.letter))
                        .resizable()
                        .interpolation(.high)
                        .frame(width: square * 0.92, height: square * 0.92)
                        .offset(x: margin + CGFloat(piece.column) * square + square * 0.04,
                                y: margin + CGFloat(piece.row) * square + square * 0.04)
                }
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color(hex: 0xE8C27A).opacity(lit ? 0.55 : 0), lineWidth: 1)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private static func pictureName(_ letter: Character) -> String {
        let side: String = letter.isUppercase ? "w" : "b"
        return "cutout-\(side)\(String(letter).uppercased())"
    }

    private static func shadowName(_ letter: Character) -> String {
        "cutout-shadow-\(String(letter).uppercased())"
    }
}

// MARK: - Pieces of the page

struct HomeAuroraSection: View {
    let title: String
    let palette: HomeAuroraPalette
    var note: String? = nil
    /// Makes the note a quiet link in the heading's corner ("All rivals ›").
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 22, weight: .medium, design: .serif))
                    .foregroundStyle(palette.ink)
                // A slight gold underline.
                LinearGradient(colors: [palette.gold, palette.gold.opacity(0)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: 64, height: 1.5)
            }
            Spacer()
            if let note, let action {
                Button(action: action) {
                    HStack(spacing: 3) {
                        Text(note)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .font(.app(size: 13, weight: .semibold))
                    .foregroundStyle(palette.goldInk)
                    // A bigger target than it looks, without making the heading taller.
                    .contentShape(Rectangle().inset(by: -12))
                }
                .buttonStyle(.plain)
            } else if let note {
                Text(note)
                    .font(.app(size: 13, weight: .semibold))
                    .foregroundStyle(palette.ink2)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 12)
        .accessibilityAddTraits(.isHeader)
    }
}

/// One Bento tile: plain card or a color gradient, a small caps label, and what's in it.
struct HomeAuroraTile<Content: View>: View {
    let eyebrow: String
    let palette: HomeAuroraPalette
    let fill: LinearGradient?
    var mark: String? = nil
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Text(eyebrow.uppercased())
                    .font(.app(size: 11, weight: .bold))
                    .tracking(1.3)
                    .opacity(fill == nil ? 1 : 0.85)
                    .foregroundStyle(fill == nil ? palette.ink2 : Color.white)
                content()
                Spacer(minLength: 0)
            }
            .foregroundStyle(fill == nil ? palette.ink : Color.white)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .background(alignment: .bottomTrailing) {
                if let mark {
                    Glyph(name: mark, size: 86, weight: .bold)
                        .foregroundStyle(Color.white.opacity(0.22))
                        .offset(x: 14, y: 14)
                }
            }
            .background {
                if let fill {
                    shape.fill(fill)
                } else {
                    Color.clear.auroraCard(shape, palette: palette)
                }
            }
            .clipShape(shape)
        }
        .buttonStyle(HomeStagePress())
    }
}

/// The room: deep ink (ivory by day) with a soft glow at the top and fine gold rings engraved
/// around where the board sits, like a watch dial. The glow keeps time (Alex picked it,
/// 2026-11-29): warm peach at dawn, gold at noon, the violet and rose it always wore at dusk,
/// and deep blue with a few still stars at night. Settings > Appearance > Sky keeps time off
/// holds the evening light all day, as Home looked before.
/// On the ivory and stone pages the same hours are pale light (`HomeSky.dayLeft`): the night
/// room's deep tones went to a grey smudge on cream.
struct HomeAuroraBackdrop: View {
    let palette: HomeAuroraPalette

    @AppStorage(HomeSky.key) private var keepsTime = true

    var body: some View {
        // Once a minute is plenty: the light moves over hours, and the change is never seen happen.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let sky = keepsTime ? HomeSky.at(HomeSky.hour(of: context.date)) : HomeSky.evening
            GeometryReader { geo in
                let w: CGFloat = geo.size.width
                ZStack(alignment: .top) {
                    LinearGradient(colors: [palette.bg, palette.bgLow], startPoint: .top, endPoint: .bottom)
                    glow(palette.dark ? sky.left : sky.dayLeft, opacity: 0.42,
                         at: CGPoint(x: w * 0.12, y: 40), size: w * 1.0)
                    glow(palette.dark ? sky.right : sky.dayRight, opacity: 0.34,
                         at: CGPoint(x: w * 0.92, y: 20), size: w * 0.9)
                    glow(Color(hex: 0xE8C27A), opacity: 0.12, at: CGPoint(x: w * 0.5, y: 420), size: w * 1.2)
                    if palette.dark && sky.stars > 0 {
                        HomeSkyStars(width: w)
                            .opacity(sky.stars)
                    }
                }
                .animation(.easeInOut(duration: 2), value: sky)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func glow(_ color: Color, opacity: Double, at point: CGPoint, size: CGFloat) -> some View {
        Ellipse()
            .fill(RadialGradient(colors: [color.opacity(opacity * palette.glow), color.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size * 0.8)
            .position(point)
    }
}

/// Home's light at one time of day: the two glows at the top and how many stars show.
struct HomeSky: Equatable {
    /// Settings > Appearance > Sky keeps time.
    static let key = "home.skyKeepsTime"

    let leftHex: UInt32
    let rightHex: UInt32
    /// The same hour on the ivory and stone pages: pale light that tints the cream, where the
    /// night room's deep tones only dulled it.
    let dayLeftHex: UInt32
    let dayRightHex: UInt32
    /// 0 by day, 1 deep in the night.
    let stars: Double

    var left: Color { Color(hex: leftHex) }
    var right: Color { Color(hex: rightHex) }
    var dayLeft: Color { Color(hex: dayLeftHex) }
    var dayRight: Color { Color(hex: dayRightHex) }

    /// Obsidian dusk & night tones: warm champagne amber from the left balanced by cool architectural slate.
    /// By day: amber and lavender at dusk, periwinkle and mauve at night, peach and pale blue at
    /// dawn, champagne at noon.
    static let evening = HomeSky(leftHex: 0x4A3C2A, rightHex: 0x282E42, dayLeftHex: 0xF2C58A, dayRightHex: 0xC9BFE6, stars: 0)
    static let night = HomeSky(leftHex: 0x1D2842, rightHex: 0x2B243B, dayLeftHex: 0xAFC0E8, dayRightHex: 0xC7B8E0, stars: 1)
    static let dawn = HomeSky(leftHex: 0xC88A56, rightHex: 0x4C556E, dayLeftHex: 0xFFC79A, dayRightHex: 0xC9D6F2, stars: 0)
    static let noon = HomeSky(leftHex: 0xD8B064, rightHex: 0x8F7248, dayLeftHex: 0xFFE3A6, dayRightHex: 0xFFF1CF, stars: 0)

    /// The sky's set points through the day, by the hour: it rests at each and slides between.
    static let marks: [(hour: Double, sky: HomeSky)] = [
        (0, night), (5, night), (7, dawn), (10.5, noon), (14.5, noon), (18, evening), (20, evening), (22, night), (24, night)
    ]

    /// The hour now on the phone's clock, 0 up to 24. A test or a picture can set it with `-skyHour 23`.
    static func hour(of date: Date, calendar: Calendar = .current, defaults: UserDefaults = .standard) -> Double {
        if defaults.object(forKey: "skyHour") != nil { return min(max(defaults.double(forKey: "skyHour"), 0), 24) }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
    }

    /// The sky at this hour, blended between the two marks around it.
    static func at(_ hour: Double) -> HomeSky {
        let hour = min(max(hour, 0), 24)
        guard let upper = marks.firstIndex(where: { $0.hour >= hour }), upper > 0 else { return marks[0].sky }
        let (h0, a) = marks[upper - 1]
        let (h1, b) = marks[upper]
        let t = h1 > h0 ? (hour - h0) / (h1 - h0) : 0
        // Eased, so each change settles softly into the next rest.
        let eased = t * t * (3 - 2 * t)
        return HomeSky(leftHex: mix(a.leftHex, b.leftHex, eased), rightHex: mix(a.rightHex, b.rightHex, eased),
                       dayLeftHex: mix(a.dayLeftHex, b.dayLeftHex, eased),
                       dayRightHex: mix(a.dayRightHex, b.dayRightHex, eased),
                       stars: a.stars + (b.stars - a.stars) * eased)
    }

    private static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func channel(_ shift: UInt32) -> UInt32 {
            let x = Double((a >> shift) & 0xFF), y = Double((b >> shift) & 0xFF)
            return UInt32((x + (y - x) * t).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }
}

/// A few still stars high in the night glow, scattered the same way every time, never twinkling.
struct HomeSkyStars: View {
    let width: CGFloat

    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 0x5EED_57A2
            for _ in 0..<16 {
                let x = CrowdRing.next(&seed) * size.width
                let y = 14 + pow(CrowdRing.next(&seed), 1.3) * 150
                let r = 0.6 + CrowdRing.next(&seed) * 0.9
                let glow = 0.35 + CrowdRing.next(&seed) * 0.5
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                             with: .color(.white.opacity(glow)))
            }
        }
        .frame(width: width, height: 180)
        .allowsHitTesting(false)
    }
}

/// The board's ground: a slab of veined marble (Calacatta by day, Nero Marquina by night) behind
/// the turning board, melting softly into the room below it.
struct HomeAuroraMarble: View {
    let palette: HomeAuroraPalette
    /// Where "Beauty of Chess" is cut, from the top of the slab, and how much of it shows (0 to 1).
    var carvingTop: CGFloat = 0
    var carving: Double = 0

    var body: some View {
        // The slab is exactly its frame: the image fills it from the top and nothing spills
        // above (a bare scaled-to-fill image would grow past its frame and creep up behind the header).
        Color.clear
            .overlay(alignment: .top) {
                Image(palette.dark ? "home-marble-dark" : "home-marble")
                    .resizable()
                    .scaledToFill()
                    .overlay {
                        if palette.middle {
                            palette.bg.opacity(0.32)
                        }
                    }
            }
            .overlay(alignment: .top) {
                // Part of the slab: cut, clipped and faded with it.
                if carving > 0 {
                    HomeAuroraCarving(palette: palette, reveal: carving)
                        .padding(.top, carvingTop)
                }
            }
            .clipped()
            // By day the slab's top edge melts into the sky's light under the header's gold
            // line: white marble cut straight across the cream read as a hard band. The night
            // slab keeps its clean edge.
            .mask(LinearGradient(stops: [.init(color: palette.dark ? .black : .clear, location: 0),
                                         .init(color: .black, location: palette.dark ? 0 : 0.07),
                                         .init(color: .black, location: 0.84),
                                         .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Fine engraved rings: circles in step, crossed by a slow rosette of offset circles.
struct HomeAuroraRings: View {
    let color: Color
    let opacity: Double

    var body: some View {
        Canvas { gc, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer: CGFloat = min(size.width, size.height) / 2
            let style = GraphicsContext.Shading.color(color.opacity(opacity))
            for i in 1...22 {
                let r: CGFloat = outer * CGFloat(i) / 22
                gc.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
                          with: style, lineWidth: 0.5)
            }
            let petals: Int = 36
            let r: CGFloat = outer * 0.42
            for i in 0..<petals {
                let angle: Double = Double(i) / Double(petals) * 2 * Double.pi
                let cx: CGFloat = center.x + CGFloat(cos(angle)) * outer * 0.2
                let cy: CGFloat = center.y + CGFloat(sin(angle)) * outer * 0.2
                gc.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)),
                          with: style, lineWidth: 0.4)
            }
        }
        .allowsHitTesting(false)
    }
}

/// A glass tab bar (Today, Learn, Rooms, You) with the gold knight as its own round button.
/// You came back beside Rooms (Alex, 2026-11-09) so Settings is one tap from the bar. The Rating
/// at the top opened it too until it became the door to the road to the throne (2026-11-29).
struct HomeAuroraTabBar: View {
    let palette: HomeAuroraPalette
    /// The glass Analyze button with the scan mark (Alex picked C, 2026-11-24).
    let analyze: () -> Void
    /// Home is Today, so its own button goes back to the top of the page.
    var today: () -> Void = {}
    let learn: () -> Void
    let rooms: () -> Void
    let you: () -> Void
    /// The gold knight is Play now: a tap (or a hold) grows its gold vine menu (Alex, 2026-11-24).
    var play: () -> Void = {}
    /// Where the gold knight's center sits, in Home's own space, for the menu's vines.
    var knightAt: (CGPoint) -> Void = { _ in }
    var menuOpen: Bool = false
    static let space = "home.aurora"
    /// The two round buttons beside the tabs.
    static let coin: CGFloat = 58
    /// A finger is on the gold knight: it gives a little, like every other button here.
    @State private var knightPressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sheenShift: CGFloat = -1.3

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                tab("Today", icon: .today, on: true, action: today)
                tab("Learn", icon: .learn, on: false, action: learn)
                tab("Rooms", icon: .rooms, on: false, thumps: true, action: rooms)
                tab("You", icon: .you, on: false, thumps: true, action: you)
            }
            .padding(.horizontal, 4)
            .frame(height: 64)
            .background { GlassSurface(shape: Capsule(), tint: palette.dark ? Color(hex: 0x12141A) : nil) }
            analyzeButton
            knight
        }
        .task(id: reduceMotion) {
            guard !reduceMotion, !Welcome.isUnderTest else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5.5))
                guard !Task.isCancelled else { break }
                sheenShift = -1.3
                withAnimation(.easeInOut(duration: 1.05)) {
                    sheenShift = 1.4
                }
            }
        }
    }

    /// Analyze gets its own clear button: a little board inside camera corners, so a new player
    /// reads "scan a board" at a glance (Alex picked C, 2026-11-24).
    private var analyzeButton: some View {
        Button(action: analyze) {
            VStack(spacing: 2) {
                ScanBoardGlyph()
                    .frame(width: 26, height: 25)
                Text("Analyze")
                    .font(.app(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(palette.dark ? Color(hex: 0xE8C27A) : Color(hex: 0x8A5F1E))
            .frame(width: Self.coin, height: Self.coin)
            .background { GlassSurface(shape: Circle(), tint: palette.dark ? Color(hex: 0x12141A) : nil) }
            .contentShape(Circle())
        }
        .buttonStyle(HomeStagePress())
        .accessibilityLabel("Analyze")
        .accessibilityHint("Scan a board from a photo, or set one up")
    }

    /// The gold coin itself: the Gilded knight over Play, morphing smoothly into a close mark while open.
    private var knightFace: some View {
        VStack(spacing: 1) {
            ZStack {
                AnalyzeKnightGlyph()
                    .frame(width: 23, height: 28)
                    .opacity(menuOpen ? 0 : 1)
                    .rotationEffect(.degrees(menuOpen ? 60 : 0))
                    .scaleEffect(menuOpen ? 0.55 : 1)
                Image(systemName: "xmark")
                    .font(.system(size: 19, weight: .bold))
                    .opacity(menuOpen ? 1 : 0)
                    .rotationEffect(.degrees(menuOpen ? 0 : -60))
                    .scaleEffect(menuOpen ? 1 : 0.55)
            }
            .frame(height: 28)
            Text(menuOpen ? "Close" : "Play")
                .font(.app(size: 10, weight: .semibold))
        }
        .foregroundStyle(Color(hex: 0x2A1C08))
        .frame(width: Self.coin, height: Self.coin)
        .background {
            Circle().fill(RadialGradient(stops: [.init(color: Color(hex: 0xFFF1CC), location: 0),
                                                 .init(color: Color(hex: 0xE8C27A), location: 0.45),
                                                 .init(color: Color(hex: 0xA66F25), location: 1)],
                                         center: UnitPoint(x: 0.32, y: 0.26), startRadius: 0,
                                         endRadius: 37))
        }
        .overlay {
            LinearGradient(
                colors: [.clear, Color.white.opacity(0.42), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(width: Self.coin * 0.45, height: Self.coin * 1.6)
            .rotationEffect(.degrees(22))
            .offset(x: sheenShift * Self.coin)
            .clipShape(Circle())
            .allowsHitTesting(false)
        }
        .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
        // The Play coin glows a little in its own gold.
        .shadow(color: Color(hex: 0xE8C27A).opacity(0.35), radius: 10)
        .shadow(color: .black.opacity(palette.dark ? 0.5 : 0.18), radius: 14, y: 8)
        .animation(Motion.change, value: menuOpen)
    }

    /// The gold knight carries its name like the tabs do: Play, opening the vine menu.
    private var knight: some View {
                knightFace
                    .contentShape(Circle())
                    // The app's main button answered a touch with nothing until the finger
                    // lifted (audit, 2026-11-12): it now sinks a touch while pressed.
                    .scaleEffect(knightPressed ? 0.94 : 1)
                    .brightness(knightPressed ? -0.04 : 0)
                    .animation(.spring(response: 0.25, dampingFraction: 0.7), value: knightPressed)
                    // A tap opens the menu; a hold still does too, for hands that learned it.
                    .onTapGesture(perform: play)
                    .onLongPressGesture(minimumDuration: 0.35, perform: play) { pressing in
                        knightPressed = pressing
                    }
                    .onGeometryChange(for: CGPoint.self) { proxy in
                        let frame = proxy.frame(in: .named(Self.space))
                        return CGPoint(x: frame.midX, y: frame.midY)
                    } action: { knightAt($0) }
                    .accessibilityElement()
                    .accessibilityLabel("Play")
                    .accessibilityIdentifier("homePlayKnight")
                    .accessibilityHint("Training, Today's Move, Puzzles and A friend")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default) { play() }
    }

    /// `thumps`: its panel answers with a thump as it opens, so the button itself stays quiet.
    private func tab(_ title: String, icon: HomeTabIcon.Kind, on: Bool, thumps: Bool = false,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // The icons stand out (Alex, 2026-11-08): larger, in full ink, the selected one in gold.
            VStack(spacing: 3) {
                HomeTabIcon(kind: icon,
                            color: on ? (palette.dark ? Color(hex: 0xE8C27A) : Color(hex: 0xB7832E)) : palette.ink.opacity(0.82))
                    .frame(width: 27, height: 27)
                Text(title)
                    .font(.app(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(height: 14)
            }
            .foregroundStyle(on ? palette.ink : palette.ink2)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Capsule().fill(on ? palette.glassHi : .clear))
            // The tab you're on wears a fine gold rim.
            .overlay { if on { PolishedEdge(shape: Capsule(), edge: .pill, dark: palette.dark) } }
            .contentShape(Capsule())
        }
        .buttonStyle(HomeStagePress(ticks: !thumps))
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The bottom bar's tab icons (Alex, 2026-11-07: "Do B but make the You and Rooms from A").
/// Today and Learn are solid chess pieces in gold leaf: a pawn at sunrise and a bishop.
/// Rooms and You are engraved lines, a castle gate and a crowned shield, drawn a touch heavier so
/// they hold their own beside them.
/// Drawn on a 26-point grid; the selected tab shows in gold.
struct HomeTabIcon: View {
    enum Kind { case today, learn, rooms, you }

    let kind: Kind
    let color: Color

    var body: some View {
        Canvas { context, size in
            let k = min(size.width, size.height) / 26
            context.translateBy(x: (size.width - 26 * k) / 2, y: (size.height - 26 * k) / 2)
            context.scaleBy(x: k, y: k)
            let shading = GraphicsContext.Shading.color(color)
            let line = StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round)
            switch kind {
            case .today:
                // A pawn at sunrise.
                context.fill(Path(ellipseIn: CGRect(x: 9.5, y: 3.5, width: 7, height: 7)), with: shading)
                context.fill(Path { p in
                    p.move(to: CGPoint(x: 10, y: 12)); p.addLine(to: CGPoint(x: 16, y: 12))
                    p.addLine(to: CGPoint(x: 17.5, y: 20)); p.addLine(to: CGPoint(x: 8.5, y: 20)); p.closeSubpath()
                    p.addRect(CGRect(x: 7, y: 21, width: 12, height: 2.5))
                }, with: shading)
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: 3, y: 7)); p.addLine(to: CGPoint(x: 6, y: 7))
                    p.move(to: CGPoint(x: 20, y: 7)); p.addLine(to: CGPoint(x: 23, y: 7))
                    p.move(to: CGPoint(x: 13, y: 1)); p.addLine(to: CGPoint(x: 13, y: 2.5))
                }, with: shading, style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            case .learn:
                // A bishop, its mitre cut with the slit.
                context.drawLayer { layer in
                    layer.fill(Path { p in
                        p.move(to: CGPoint(x: 13, y: 2))
                        p.addCurve(to: CGPoint(x: 18, y: 11), control1: CGPoint(x: 16, y: 5), control2: CGPoint(x: 18, y: 8))
                        p.addCurve(to: CGPoint(x: 15.5, y: 15), control1: CGPoint(x: 18, y: 13), control2: CGPoint(x: 16.5, y: 14.5))
                        p.addLine(to: CGPoint(x: 17, y: 20)); p.addLine(to: CGPoint(x: 9, y: 20))
                        p.addLine(to: CGPoint(x: 10.5, y: 15))
                        p.addCurve(to: CGPoint(x: 8, y: 11), control1: CGPoint(x: 9.5, y: 14.5), control2: CGPoint(x: 8, y: 13))
                        p.addCurve(to: CGPoint(x: 13, y: 2), control1: CGPoint(x: 8, y: 8), control2: CGPoint(x: 10, y: 5))
                        p.closeSubpath()
                        p.addRect(CGRect(x: 7, y: 21, width: 12, height: 2.5))
                    }, with: shading)
                    layer.blendMode = .destinationOut
                    layer.stroke(Path { p in
                        p.move(to: CGPoint(x: 14.5, y: 6)); p.addLine(to: CGPoint(x: 11.5, y: 10))
                    }, with: .color(.black), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                }
            case .you:
                // A crowned shield, engraved with subtle weight to balance Today & Learn.
                let shield = Path { p in
                    p.move(to: CGPoint(x: 5, y: 7)); p.addLine(to: CGPoint(x: 21, y: 7)); p.addLine(to: CGPoint(x: 21, y: 13))
                    p.addCurve(to: CGPoint(x: 13, y: 23), control1: CGPoint(x: 21, y: 18), control2: CGPoint(x: 17, y: 21))
                    p.addCurve(to: CGPoint(x: 5, y: 13), control1: CGPoint(x: 9, y: 21), control2: CGPoint(x: 5, y: 18))
                    p.closeSubpath()
                }
                context.fill(shield, with: .color(color.opacity(0.18)))
                context.stroke(shield, with: shading, style: line)
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: 9, y: 11)); p.addLine(to: CGPoint(x: 11, y: 9)); p.addLine(to: CGPoint(x: 13, y: 11))
                    p.addLine(to: CGPoint(x: 15, y: 9)); p.addLine(to: CGPoint(x: 17, y: 11)); p.addLine(to: CGPoint(x: 17, y: 13))
                    p.addLine(to: CGPoint(x: 9, y: 13)); p.closeSubpath()
                }, with: shading, style: line)
            case .rooms:
                // A castle gate, engraved with subtle weight to balance Today & Learn.
                let gate = Path { p in
                    p.move(to: CGPoint(x: 4, y: 23))
                    for (x, y) in [(4, 9), (7, 9), (7, 6), (10, 6), (10, 9), (16, 9), (16, 6), (19, 6), (19, 9), (22, 9), (22, 23)] {
                        p.addLine(to: CGPoint(x: x, y: y))
                    }
                    p.closeSubpath()
                }
                context.fill(gate, with: .color(color.opacity(0.18)))
                context.stroke(gate, with: shading, style: line)
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: 10, y: 23)); p.addLine(to: CGPoint(x: 10, y: 17))
                    p.addArc(center: CGPoint(x: 13, y: 17), radius: 3, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                    p.addLine(to: CGPoint(x: 16, y: 23))
                }, with: shading, style: line)
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: 12, y: 17)); p.addLine(to: CGPoint(x: 12, y: 23))
                    p.move(to: CGPoint(x: 14, y: 17)); p.addLine(to: CGPoint(x: 14, y: 23))
                }, with: .color(color.opacity(0.7)), style: line)
            }
        }
        .accessibilityHidden(true)
    }
}


// MARK: - A card's body and edge

/// A Home card's body and its edge: the gilded edge, a little light on the card's top, a faint
/// glow of its own color from the corner, and (by day) a soft shadow that lifts the white card
/// off the page.
struct HomeAuroraCardBack<S: InsettableShape>: ViewModifier {
    let shape: S
    let palette: HomeAuroraPalette
    /// The one to look at: your move.
    var lit = false
    /// A color glowing faintly from the top left corner.
    var glow: Color?
    var fill: Double = 1

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(palette.card.opacity(fill))
                    if palette.dark {
                        shape.fill(LinearGradient(colors: [Color.white.opacity(0.04), .clear],
                                                  startPoint: .top, endPoint: .center))
                    }
                    if let glow {
                        RadialGradient(colors: [glow.opacity(glowStrength), glow.opacity(0)],
                                       center: .topLeading, startRadius: 0, endRadius: 220)
                            .clipShape(shape)
                    }
                }
                .shadow(color: .black.opacity(lift), radius: 10, y: 4)
                .allowsHitTesting(false)
            }
            .overlay { PolishedEdge(shape: shape, edge: lit ? .lit : .card, dark: palette.dark) }
    }

    private var glowStrength: Double { palette.dark ? 0.16 : 0.11 }

    /// By day a soft shadow lifts the white card off the page.
    private var lift: Double { palette.dark ? 0 : 0.06 }
}

extension View {
    func auroraCard<S: InsettableShape>(_ shape: S, palette: HomeAuroraPalette, lit: Bool = false,
                                        glow: Color? = nil, fill: Double = 1) -> some View {
        modifier(HomeAuroraCardBack(shape: shape, palette: palette, lit: lit, glow: glow, fill: fill))
    }

    func staggeredEntrance(shown: Bool, index: Int, reduceMotion: Bool) -> some View {
        let offsetY: CGFloat = (shown || reduceMotion) ? 0 : 14
        return self
            .opacity(shown ? 1 : 0)
            .offset(y: offsetY)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : Motion.stagger(index), value: shown)
    }
}
