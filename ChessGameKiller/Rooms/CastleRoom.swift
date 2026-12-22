import AVFoundation
import SwiftUI

/// The castle's rooms, behind Rooms on Home (Alex, 2026-11-14: "5, 7, 8. Make sure there's an
/// introductory video"): the Trophy Hall, Famous Games and the Dungeon. All free. Each opens on
/// its own short film the first time; after that the room opens at once, with a small button to
/// watch the film again. Films are bundled in Rooms/Films: `room-<slug>-film.mp4` (9:16, five
/// seconds, silent) and `room-<slug>-card.jpg` (its last frame, the room's backdrop).
enum CastleRoom: String, Identifiable, CaseIterable {
    case trophies, famous, dungeon

    var id: String { rawValue }

    var slug: String {
        switch self {
        case .trophies: return "trophy-hall"
        case .famous: return "famous-games"
        case .dungeon: return "dungeon"
        }
    }

    var title: String {
        switch self {
        case .trophies: return "Trophy Hall"
        case .famous: return "Famous Games"
        case .dungeon: return "The Dungeon"
        }
    }

    var filmURL: URL? { Bundle.main.url(forResource: "room-\(slug)-film", withExtension: "mp4") }
    var cardImage: UIImage? {
        Bundle.main.path(forResource: "room-\(slug)-card", ofType: "jpg").flatMap(UIImage.init(contentsOfFile:))
    }

    // MARK: Films seen

    static let seenKey = "rooms.filmsSeen"

    func filmSeen(_ defaults: UserDefaults = .standard) -> Bool {
        (defaults.stringArray(forKey: Self.seenKey) ?? []).contains(rawValue)
    }

    func markFilmSeen(_ defaults: UserDefaults = .standard) {
        var all = defaults.stringArray(forKey: Self.seenKey) ?? []
        guard !all.contains(rawValue) else { return }
        all.append(rawValue)
        defaults.set(all, forKey: Self.seenKey)
    }
}

/// The castle's colors: architectural dark obsidian, smoked Liquid Glass, and champagne gold.
enum CastleStyle {
    static let stone = Color(hex: 0x0B0C0F)
    static let panel = Color.white.opacity(0.055)
    static let edge = Color.white.opacity(0.14)
    static let gold = Polish.goldBase(dark: true)
    static let ink = Color(hex: 0xF6F2EA)
    static let ink2 = Color(hex: 0xF6F2EA).opacity(0.68)
    static let titleFont = "Cinzel-Bold"
}

/// One room, full screen: its film the first time, then the room over its backdrop.
struct CastleRoomScreen: View {
    let room: CastleRoom
    let theme: BoardTheme
    @State private var filmPlaying: Bool
    @Environment(\.dismiss) private var dismiss

    init(room: CastleRoom, theme: BoardTheme) {
        self.room = room
        self.theme = theme
        _filmPlaying = State(initialValue: !room.filmSeen() && room.filmURL != nil)
    }

    var body: some View {
        ZStack {
            CastleBackdrop(room: room)
            if filmPlaying {
                RoomFilm(room: room) {
                    room.markFilmSeen()
                    withAnimation(.easeOut(duration: 0.5)) { filmPlaying = false }
                }
                .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    header
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                .overlay { HeaderVeil(header: Self.headerHeight) { CastleBackdrop(room: room) } }
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .tint(CastleStyle.gold)
    }

    private var header: some View {
        ZStack {
            Text(room.title.uppercased())
                .font(.custom(CastleStyle.titleFont, size: 17, relativeTo: .headline))
                .tracking(2.4)
                .foregroundStyle(CastleStyle.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                // Room for the round button on each side, so the whole name always shows (Alex,
                // 2026-12-14: "THE DUNGEO…" ran under the Watch again pill).
                .padding(.horizontal, 52)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(CastleStyle.ink)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.09)))
                        .overlay { Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75) }
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                Spacer(minLength: 0)
                if room.filmURL != nil {
                    Button {
                        withAnimation(.easeIn(duration: 0.3)) { filmPlaying = true }
                    } label: {
                        // A round play button, the twin of the close button: the words would crowd the name.
                        Image(systemName: "play.fill")
                            .font(.system(size: 12, weight: .bold))
                            .offset(x: 1)
                            .foregroundStyle(CastleStyle.ink)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.white.opacity(0.09)))
                            .overlay { Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75) }
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Watch again")
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 52)
        .glassPane(Capsule(style: .continuous))
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    /// The header with its margins, as tall as they add up to above.
    private static let headerHeight: CGFloat = 6 + 52 + 4

    @ViewBuilder
    private var content: some View {
        switch room {
        case .trophies: TrophyHallView(theme: theme)
        case .famous: FamousGamesView(theme: theme)
        case .dungeon: DungeonView(theme: theme)
        }
    }
}

/// The room's last film frame, darkened toward the bottom so the room reads over it.
struct CastleBackdrop: View {
    let room: CastleRoom

    var body: some View {
        CastleStyle.stone
            .overlay(alignment: .top) {
                if let image = room.cardImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .clipped()
                        .opacity(0.55)
                }
            }
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0),
                                       .init(color: .black.opacity(0.55), location: 0.35),
                                       .init(color: CastleStyle.stone.opacity(0.94), location: 0.7)],
                               startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// The page's own back again, just under a header that stays put: what scrolls away fades into it
/// there instead of ending in a straight cut. It is gone before the page's first words, so a page
/// at rest looks the same with it. For the castle's rooms and the army.
struct HeaderVeil<Backdrop: View>: View {
    /// How far under the clock the header ends.
    let header: CGFloat
    @ViewBuilder let backdrop: Backdrop

    var body: some View {
        GeometryReader { geo in
            let top: CGFloat = geo.safeAreaInsets.top + header
            backdrop
                .mask {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: top)
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: 12)
                        Color.clear
                    }
                    .ignoresSafeArea()
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The room's film, full screen. A tap skips it; at its end it gives way to the room.
struct RoomFilm: View {
    let room: CastleRoom
    let done: () -> Void
    @State private var player: AVPlayer?
    @State private var titleShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Color.black
            .overlay {
                if let image = room.cardImage {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .overlay {
                if let player {
                    RivalFilmLayer(player: player)
                }
            }
            .overlay(alignment: .bottom) {
                Text(room.title.uppercased())
                    .font(.custom(CastleStyle.titleFont, size: 30, relativeTo: .largeTitle))
                    .tracking(4)
                    .foregroundStyle(CastleStyle.ink)
                    .shadow(color: .black.opacity(0.8), radius: 12)
                    .padding(.bottom, 90)
                    .opacity(titleShown ? 1 : 0)
                    .offset(y: titleShown ? 0 : 12)
            }
            .clipped()
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { finish() }
            .accessibilityElement()
            .accessibilityLabel("\(room.title) film")
            .accessibilityHint("Tap to skip")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { finish() }
            .onAppear(perform: start)
            .onDisappear { player?.pause() }
            // The end can be posted off the main thread: brought back to it, as the other films do.
            .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)
                .receive(on: DispatchQueue.main)) { note in
                guard let item = note.object as? AVPlayerItem, item === player?.currentItem else { return }
                finish()
            }
            // Leaving the app pauses a film; coming back picks it up where it stopped.
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                player?.play()
            }
    }

    private func start() {
        guard let url = room.filmURL else {
            done()
            return
        }
        // The film is silent: it never stops music the player has on.
        let made = AVPlayer(url: url)
        made.isMuted = true
        made.preventsDisplaySleepDuringVideoPlayback = true
        player = made
        made.play()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 1.2).delay(1.6)) { titleShown = true }
    }

    private func finish() {
        guard player != nil else { return }
        player?.pause()
        player = nil
        done()
    }
}

/// A smoked Liquid Glass architectural plaque with subtle specular sheen and optical rim.
struct CastleCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial.opacity(0.52))
                    shape.fill(LinearGradient(
                        colors: [Color.white.opacity(0.08), Color.white.opacity(0.025), Color.white.opacity(0.045)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    PolishedEdge(shape: shape, edge: .card, dark: true).environment(\.polishMetal, nil)
                }
                .shadow(color: Color.black.opacity(0.36), radius: 12, y: 6)
            }
    }
}

/// A small gold heading between rules, for a room's sections.
struct CastleSectionTitle: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(CastleStyle.edge).frame(height: 0.75)
            Text(text.uppercased())
                .font(.custom(CastleStyle.titleFont, size: 13, relativeTo: .caption))
                .tracking(2)
                .foregroundStyle(CastleStyle.gold)
                .fixedSize()
            Rectangle().fill(CastleStyle.edge).frame(height: 0.75)
        }
        .padding(.top, 8)
        .accessibilityAddTraits(.isHeader)
    }
}
