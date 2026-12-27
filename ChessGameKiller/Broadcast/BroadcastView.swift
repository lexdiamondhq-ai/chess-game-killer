import ChessKit
import SwiftUI

/// Where everything in the King's hall sits on a sideways phone. The films are drawn 1920 by
/// 1080 and fill the screen; a phone is wider than that, so the picture loses a little of its
/// top and more of its foot (the table's pedestal), never its sides, where the dragons are.
struct BroadcastLayout: Equatable {
    static let scene = CGSize(width: 1920, height: 1080)
    /// Of the height that doesn't fit, the share cut from the top.
    static let topShare: CGFloat = 0.15

    let size: CGSize
    /// Whose scene: where the board may float differs.
    var hall: BroadcastHall = .ashenKing

    /// Points for each of the film's pixels.
    var scale: CGFloat { max(size.width / Self.scene.width, size.height / Self.scene.height) }

    /// The film's frame on the screen.
    var sceneFrame: CGRect {
        let width = Self.scene.width * scale
        let height = Self.scene.height * scale
        return CGRect(x: (size.width - width) / 2, y: -(height - size.height) * Self.topShare,
                      width: width, height: height)
    }

    /// The screen's height for a height in the film.
    func y(_ sceneY: CGFloat) -> CGFloat { sceneFrame.minY + sceneY * scale }

    /// The board floats between the two heads, down to the pieces on the table: a third bigger
    /// than it was at first, so a finger finds its squares, and both faces stay in sight (Alex,
    /// 2026-12-22). A flat board is all squares, so it is a little narrower and hangs lower.
    func boardFrame(aspect: CGFloat) -> CGRect {
        let flat = aspect < 1.1
        let limits = hall.boardLimits(flat: flat)
        // The standing board's picture keeps some air of its own above the far pieces.
        let top = max(flat ? 8 : 4, y(24))
        let width = max(0, min((y(limits.floor) - top) * aspect, limits.widest * scale))
        let height = width / max(aspect, 0.01)
        return CGRect(x: sceneFrame.minX + limits.middle * scale - width / 2, y: top, width: width, height: height)
    }

    /// The room under the board where the hint's words and the result hang.
    static func words(under board: CGRect) -> CGRect {
        CGRect(x: board.midX - 180, y: board.maxY, width: 360, height: 58)
    }
}

/// The King's hall: the game against the Ashen King with the phone on its side (and, the same
/// way, the Cub's forest: `BroadcastHall`). His films and
/// your challenger's play behind the real board, which is played on as always and floats in the
/// sky with no frame around it; each clock sits by its player's name, and 3D / Flat, Undo and
/// Hints by your challenger. Turning the phone upright brings back the game screen with
/// everything else.
struct BroadcastView: View {
    let match: MatchController
    let theme: BoardTheme

    @State private var stage = BroadcastStage()
    private var hall: BroadcastHall { BroadcastHall(match.setup.level) ?? .ashenKing }
    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDimFlashingLights) private var dimsFlashes
    /// The result's words, a moment after the game ends.
    @State private var showsResult = false
    /// Where your corner and the rival's lie on the screen, as measured.
    @State private var corner = [CGRect.zero, .zero]
    private static let screen = "broadcast"

    private static let gold = Color(hex: 0xE8C27A)

    var body: some View {
        GeometryReader { geo in
            let layout = BroadcastLayout(size: geo.size, hall: hall)
            let board = layout.boardFrame(aspect: BoardView.aspect(theme, setting: sculpted3D, framing: tilt.framing))
            // What lands on the glass keeps off the board, the words under it and both corners.
            let clear: [CGRect] = [board, BroadcastLayout.words(under: board)] + corner
            ZStack(alignment: .topLeading) {
                Color.black
                ZStack(alignment: .topLeading) {
                    scene(layout.sceneFrame)
                    if let puppet = stage.puppet {
                        // The living painting, where the films were: it draws the hall and both players itself.
                        PuppetLayer(surface: puppet.surface)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    if let weather = stage.weather {
                        weatherLayers(weather)
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
                // Never farther than the film reaches over the screen's edge.
                .modifier(BroadcastJolt(drop: min(hall.jolt, max(0, -layout.sceneFrame.minY)), stamps: stage.stamps))
                foot(height: geo.size.height)
                // No frame and no shadow: the board hangs in the storm.
                BoardView(match: match, theme: theme, framing: tilt.framing, floating: true)
                    .frame(width: board.width, height: board.height)
                    .offset(x: board.minX, y: board.minY)
                BroadcastHintWords(match: match)
                    .frame(width: geo.size.width)
                    .offset(x: board.midX - geo.size.width / 2, y: board.maxY + 8)
                if showsResult, match.isOver {
                    result
                        .frame(width: geo.size.width)
                        .offset(x: board.midX - geo.size.width / 2, y: board.maxY + 8)
                        .transition(.opacity)
                }
                corners(safe: geo.safeAreaInsets)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            // The film is taller than the screen: everything hangs from the top, not the middle.
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
            .coordinateSpace(.named(Self.screen))
            .onChange(of: clear, initial: true) { _, clear in stage.keepClear(clear) }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            stage.begin(match, weather: !reduceMotion, flashes: !dimsFlashes)
            showsResult = match.isOver
        }
        .onDisappear { stage.end() }
        .onChange(of: BroadcastStage.Beat(match)) { old, new in
            stage.follow(from: old, to: new)
            guard new.over != old.over || new.game != old.game else { return }
            // The ending plays first; then its words.
            withAnimation(.easeInOut(duration: 0.8).delay(new.over ? stage.wordsAfter : 0)) { showsResult = new.over }
        }
        .onChange(of: scenePhase) { _, phase in stage.setPaused(phase != .active) }
        .onChange(of: reduceMotion) { stage.setWeather(!reduceMotion, flashes: !dimsFlashes) }
        .onChange(of: dimsFlashes) { stage.setWeather(!reduceMotion, flashes: !dimsFlashes) }
    }

    /// The still plate, and over it the King's film, the dragons' wing beats in the sky, and
    /// the challenger's film, cut to his shape.
    private func scene(_ frame: CGRect) -> some View {
        ZStack {
            if let plate = BroadcastStage.still(for: hall) {
                Image(uiImage: plate)
                    .resizable()
            }
            if let king = stage.king {
                BroadcastFilm(view: king.view)
            }
            if let sky = stage.sky {
                // The dragons' wing beats: only the top of the sky, where they fly.
                BroadcastFilm(view: sky)
                    .frame(height: frame.height * BroadcastScript.skyShare)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            if let knight = stage.knight {
                BroadcastFilm(view: knight.view)
            }
        }
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// What moves behind the players, over the films: first its light on them, then the air itself.
    private func weatherLayers(_ painter: BroadcastWeatherPainter) -> some View {
        ZStack {
            BroadcastWeatherLayer(surface: painter.glow)
                .blendMode(.colorDodge)
            BroadcastWeatherLayer(surface: painter.air)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A little shade along the foot, so the names and the switch read over the flagstones.
    private func foot(height: CGFloat) -> some View {
        LinearGradient(colors: [.clear, .black.opacity(0.5)], startPoint: .top, endPoint: .bottom)
            .frame(height: 76)
            .offset(y: height - 76)
            .allowsHitTesting(false)
    }

    /// The words under the board when the game is over.
    private var result: some View {
        VStack(spacing: 2) {
            Text(resultTitle)
                .font(.custom(HomeCarvingFont.plain, fixedSize: 17))
                .tracking(1.5)
                .foregroundStyle(Self.gold)
            Text("Turn your phone upright for the summary")
                .font(.app(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        // Smoked: the Hunter's campfire burns right behind it, and glass alone turns its yellow green.
        .background(Color(hex: 0x0D0E11).opacity(0.75), in: Capsule())
        .glassPane(Capsule(), tint: .black)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var resultTitle: String {
        hall.result(playerWon: match.winner.map { match.game.humanColors.contains($0) }, beatsRival: match.winBeatsRival)
    }

    /// A mark on the challenger's name plate for the tap tests alone, which no player sees or
    /// hears: whether the hall behind him is its films or the living painting, and, when the
    /// painting was asked for and its kit could not be read, why.
    private var challengerMark: String {
        if stage.puppet != nil { return "broadcast-challenger-living" }
        if let reason = stage.puppetFailure { return "broadcast-challenger-films: \(reason)" }
        return "broadcast-challenger"
    }

    /// Lower left, by your challenger: 3D / Flat, Undo and Hints, his name and your clock. Lower
    /// right: the rival's clock and his name. The clocks were under the board, in the room it now takes.
    private func corners(safe: EdgeInsets) -> some View {
        let you = match.setup.playerColor
        return HStack(alignment: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    BoardViewSwitch(theme: theme)
                    if match.setup.level.allowsHelp, !match.isOver {
                        BroadcastHelp(match: match)
                            .transition(.opacity)
                    }
                }
                .frame(height: 32)
                .animation(Motion.change, value: match.isOver)
                HStack(spacing: 11) {
                    name("Wolf Knight")
                        .accessibilityIdentifier(challengerMark)
                    clock(of: you, owner: "Your clock")
                }
                .frame(height: Self.nameRow)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.screen)) } action: { corner[0] = $0 }
            Spacer(minLength: 0)
            HStack(spacing: 11) {
                clock(of: you.opposite, owner: "\(match.setup.rival.name)'s clock")
                name(match.setup.rival.name)
            }
            .frame(height: Self.nameRow)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.screen)) } action: { corner[1] = $0 }
        }
        .padding(.leading, max(safe.leading, 16) + 4)
        .padding(.trailing, max(safe.trailing, 16) + 4)
        .padding(.bottom, 8)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private static let nameRow: CGFloat = 24

    private func name(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.custom(HomeCarvingFont.plain, fixedSize: 11))
            .tracking(1.6)
            .foregroundStyle(.white.opacity(0.88))
            .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
            .lineLimit(1)
            .fixedSize()
    }

    /// A player's clock, in a glass of its own; the one that runs is lit. None in a game
    /// without a clock.
    @ViewBuilder
    private func clock(of color: Piece.Color, owner: String) -> some View {
        if let clock = match.clock {
            ClockLabel(clock: clock, color: color, owner: owner, theme: theme, size: 14, lamp: AnyShape(Capsule()))
                .fixedSize()
                .padding(.horizontal, 3)
                .padding(.vertical, 2)
                .glassPane(Capsule())
        }
    }
}

/// The ground shakes a little when a hoof comes down: the scene drops and settles, up and down only.
/// The board holds still.
private struct BroadcastJolt: ViewModifier {
    let drop: Double
    let stamps: Int

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: stamps) { scene, down in
            scene.offset(y: down)
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(drop, duration: 0.05)
                CubicKeyframe(-drop * 0.45, duration: 0.09)
                CubicKeyframe(drop * 0.2, duration: 0.10)
                CubicKeyframe(0, duration: 0.12)
            }
        }
    }
}
