import SwiftUI

/// Your games with people at the top of Home, as glass pedestals (Alex picked F, 2026-12-12):
/// each game is a tall case of smoked glass in which the other side's piece stands in a beam of
/// light on a gold ring, over the name, the move and whose turn it is. A slim dashed case at the
/// end sends an invite. Two cases to a page: a third game starts a second page to swipe to, so
/// no case is ever cut off at the screen's edge and Next game stays close.
struct HomeAuroraGamesShelf: View {
    let games: [HomeCurrentGame]
    var people: [FriendPerson] = []
    let palette: HomeAuroraPalette
    /// Home is covered or resting, so nothing here moves.
    var still = false
    let open: (HomeCurrentGame) -> Void
    var invite: (() -> Void)? = nil

    /// The page of cases in front.
    @State private var page: Int? = 0

    static let perPage = 2
    static let caseHeight: CGFloat = 238
    static let inviteWidth: CGFloat = 60
    static let gap: CGFloat = 9

    /// The games shown in the cases: people only, your move first, then their move, then links sent.
    static func shown(_ games: [HomeCurrentGame]) -> [HomeCurrentGame] {
        HomeCurrentGame.sorted(games.filter { $0.kind != .computer })
    }

    /// Summary note: "2 waiting on you", "1 waiting on you", or "Their move".
    static func note(_ games: [HomeCurrentGame]) -> String? {
        let people = shown(games)
        guard !people.isEmpty else { return nil }
        let yours = people.filter(\.isYourMove).count
        return yours == 0 ? "Their move" : "\(yours) waiting on you"
    }

    /// The cases, two to a page, in the order they are shown.
    static func pages(_ games: [HomeCurrentGame]) -> [[HomeCurrentGame]] {
        let all = shown(games)
        return stride(from: 0, to: all.count, by: perPage).map { start in
            Array(all[start..<min(start + perPage, all.count)])
        }
    }

    /// The heading's note: e.g. "2 active matches", "Your move", or "1 waiting on you · 2 active".
    static func subtitle(_ games: [HomeCurrentGame]) -> String {
        let people = shown(games)
        let yours = people.filter(\.isYourMove).count
        guard yours > 0 else {
            return people.count == 1 ? "1 active match" : "\(people.count) active matches"
        }
        if people.count == 1 { return "Your move" }
        return "\(yours) waiting on you · \(people.count) active"
    }

    /// Clean opponent display name ("vs Chris" -> "Chris", keeping "Open challenge" intact).
    static func displayName(for game: HomeCurrentGame) -> String {
        if game.title.hasPrefix("vs ") {
            return String(game.title.dropFirst(3))
        }
        return game.title
    }

    /// Concise scannable metadata with move / link status surfaced first.
    static func rowMeta(for game: HomeCurrentGame) -> String {
        var parts = game.detail.components(separatedBy: " · ")
        if parts.first == "Friend" {
            parts.removeFirst()
            if parts.count >= 2 {
                let statusPart = parts.removeLast()
                parts.insert(statusPart, at: 0)
            }
            return parts.joined(separator: " · ")
        }
        if parts.first == "Online", parts.count >= 3 {
            let statusPart = parts.removeLast()
            if parts.count >= 3 {
                // "Online · 1342 · 3+2 · Move 3" -> "Online · 1342 · Move 3"
                return "\(parts[0]) · \(parts[1]) · \(statusPart)"
            }
            // "Online · 3+2 · Move 1" -> "Online · Move 1 · 3+2"
            return "\(parts[0]) · \(statusPart) · \(parts[1])"
        }
        return game.detail
    }

    /// The piece that stands in a game's case. A link nobody has taken yet is a pawn of your own
    /// color, waiting. A game under way is the other side's piece, in their color: a knight,
    /// bishop, rook, queen or king chosen by their name, so a friend keeps the same piece from
    /// one day to the next and two friends rarely share one.
    static func standing(for game: HomeCurrentGame) -> HomeAuroraStanding {
        let youAreWhite: Bool = !game.flipped
        guard game.status != .waiting else {
            return HomeAuroraStanding(kind: .pawn, white: youAreWhite)
        }
        let name: String = displayName(for: game)
        var sum: Int = 0
        for scalar in name.unicodeScalars {
            sum = (sum &* 31 &+ Int(scalar.value)) % 9_973
        }
        let cast: [HomeAuroraStanding.Kind] = HomeAuroraStanding.Kind.cast
        return HomeAuroraStanding(kind: cast[sum % cast.count], white: !youAreWhite)
    }

    var body: some View {
        let pages: [[HomeCurrentGame]] = Self.pages(games)
        VStack(spacing: 0) {
            HomeAuroraSection(title: "Your games", palette: palette, note: Self.subtitle(games))
            HStack(alignment: .top, spacing: Self.gap) {
                if pages.count > 1 {
                    pager(pages)
                } else {
                    row(pages.first ?? [])
                }
                if let invite {
                    inviteCase(action: invite)
                }
            }
            .frame(height: Self.caseHeight)
            .padding(.horizontal, 16)
            if pages.count > 1 {
                dots(count: pages.count)
            }
        }
        .onChange(of: pages.count) { _, count in
            if let current = page, current >= count { page = max(0, count - 1) }
        }
    }

    /// One page: its cases side by side, each the same width. A page with a single case out of
    /// two leaves the other half empty, so every case on every page is the same size.
    private func row(_ games: [HomeCurrentGame], fills: Bool = true) -> some View {
        HStack(alignment: .top, spacing: Self.gap) {
            ForEach(games) { game in
                HomeAuroraPedestal(game: game, palette: palette, still: still) {
                    open(game)
                }
            }
            if !fills, games.count < Self.perPage {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Two or more pages, swiped sideways: each page is as wide as the row, so the cases at rest
    /// are always whole.
    private func pager(_ pages: [[HomeCurrentGame]]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: Self.gap) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, games in
                    row(games, fills: false)
                        .containerRelativeFrame(.horizontal)
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $page)
        // Cut only at the sides, a little outside the row, so a case sliding away disappears
        // before the Invite case while the glow around a lit case stays whole.
        .scrollClipDisabled()
        .mask {
            Rectangle()
                .padding(.horizontal, -8)
                .padding(.vertical, -24)
        }
    }

    /// Fine gold dashes under the cases that say which page is in front.
    private func dots(count: Int) -> some View {
        let front: Int = page ?? 0
        return HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == front ? palette.gold : palette.gold.opacity(0.3))
                    .frame(width: index == front ? 16 : 5, height: 5)
            }
        }
        .padding(.top, 10)
        .animation(.snappy, value: front)
        .accessibilityHidden(true)
    }

    /// The slim case at the end of the row: a plus and "Invite", in a dashed gold outline.
    private func inviteCase(action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: HomeAuroraPedestal.corner, style: .continuous)
        return Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .light))
                Text("Invite")
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(palette.goldInk)
            .frame(width: Self.inviteWidth, height: Self.caseHeight)
            .background(shape.fill(palette.gold.opacity(palette.dark ? 0.035 : 0.05)))
            .overlay {
                shape.strokeBorder(palette.gold.opacity(palette.dark ? 0.42 : 0.55),
                                   style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .contentShape(shape)
        }
        .buttonStyle(HomeStagePress())
        .accessibilityLabel("Play a friend, \(HomeAuroraFriendRow.detail(people))")
        .accessibilityHint("Opens Play a friend")
    }
}

/// The piece in a game's glass case: which piece, and in which color.
struct HomeAuroraStanding: Equatable {
    enum Kind: String, CaseIterable {
        case pawn = "P", knight = "N", bishop = "B", rook = "R", queen = "Q", king = "K"

        /// The pieces a friend can be. The pawn is kept for a link nobody has taken yet.
        static let cast: [Kind] = [.knight, .bishop, .rook, .queen, .king]

        /// How tall the piece's body stands in its case, in points: a king is the tallest and a
        /// pawn the smallest, but closer together than on a board, so each fills its case.
        var height: CGFloat {
            switch self {
            case .pawn: return 76
            case .knight: return 104
            case .bishop: return 112
            case .rook: return 100
            case .queen: return 114
            case .king: return 126
            }
        }
    }

    let kind: Kind
    let white: Bool

    /// The gilded set's side-on render in Assets.xcassets/Pieces, such as "gilded-bN": Home's own
    /// ivory and black glass with gold, whichever board you play on.
    var imageName: String { "gilded-" + (white ? "w" : "b") + kind.rawValue }
}

/// One game's glass case.
struct HomeAuroraPedestal: View {
    let game: HomeCurrentGame
    let palette: HomeAuroraPalette
    var still = false
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Your move: the ring breathes and the piece floats a little.
    @State private var breathing = false

    static let corner: CGFloat = 26
    /// Where the gold ring's middle sits, from the case's top.
    private static let ringMiddle: CGFloat = 134
    private static let ringWidth: CGFloat = 116
    private static let ringHeight: CGFloat = 32
    /// How far below the ring's middle the piece's base ends, so it stands inside the ring.
    private static let footDrop: CGFloat = 5
    private static let wordsTop: CGFloat = 160

    private var waiting: Bool { game.status == .waiting }
    private var moves: Bool { game.isYourMove && !still && !reduceMotion && !Welcome.isUnderTest }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
        let standing: HomeAuroraStanding = HomeAuroraGamesShelf.standing(for: game)
        let pieceHeight: CGFloat = standing.kind.height
        Button(action: action) {
            ZStack(alignment: .top) {
                beam
                ring
                    .offset(y: Self.ringMiddle - Self.ringHeight / 2)
                HomeAuroraStandingPiece(name: standing.imageName, height: pieceHeight)
                    .shadow(color: .black.opacity(palette.dark ? 0.55 : 0.24), radius: 6, y: 5)
                    .saturation(waiting ? 0.5 : 1)
                    .opacity(waiting ? (palette.dark ? 0.3 : 0.38) : 1)
                    .offset(y: Self.ringMiddle + Self.footDrop - pieceHeight + (breathing ? -3 : 0))
                words
                    .offset(y: Self.wordsTop)
            }
            .frame(maxWidth: .infinity)
            .frame(height: HomeAuroraGamesShelf.caseHeight, alignment: .top)
            .clipShape(shape)
            .background { glass(shape) }
            .overlay { PolishedEdge(shape: shape, edge: game.isYourMove ? .lit : .card, dark: palette.dark) }
            .contentShape(shape)
        }
        .buttonStyle(HomeStagePress())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(game.title), \(game.status.words)")
        .accessibilityHint("Opens the game")
        .onAppear(perform: breathe)
        .onChange(of: moves) { _, _ in breathe() }
    }

    /// Starts the slow breath while it is your move, and lets it settle when it is not.
    private func breathe() {
        if moves {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { breathing = true }
        } else if breathing {
            withAnimation(.easeOut(duration: 0.3)) { breathing = false }
        }
    }

    /// The case itself: smoked glass by night, porcelain or warm stone by day, each warming to
    /// gold at its foot.
    private func glass(_ shape: RoundedRectangle) -> some View {
        ZStack {
            shape.fill(palette.card.opacity(palette.dark ? 0.6 : 1))
            shape.fill(LinearGradient(stops: Self.glassStops(palette), startPoint: .top, endPoint: .bottom))
        }
        .shadow(color: .black.opacity(palette.dark ? 0 : 0.06), radius: 10, y: 4)
        .allowsHitTesting(false)
    }

    private static func glassStops(_ palette: HomeAuroraPalette) -> [Gradient.Stop] {
        let sheen: Double = palette.dark ? 0.07 : 0
        let low: Double = palette.dark ? 0.012 : 0
        let warm: Double = palette.dark ? 0.1 : 0.09
        return [
            Gradient.Stop(color: Color.white.opacity(sheen), location: 0),
            Gradient.Stop(color: Color.white.opacity(low), location: 0.5),
            Gradient.Stop(color: palette.gold.opacity(warm), location: 1),
        ]
    }

    /// The beam of light the piece stands in, widening from the case's top down to the ring. It
    /// is soft at its sides and melts away into the ring, so it reads as light and never as a
    /// hard-edged tent.
    private var beam: some View {
        let light: Color = palette.dark ? Color(hex: 0xFFE2A0) : palette.gold
        let full: Double = waiting ? 0.06 : (game.isYourMove ? 0.2 : 0.12)
        let strength: Double = palette.dark ? full : full * 0.75
        let stops: [Gradient.Stop] = [
            Gradient.Stop(color: light.opacity(0), location: 0),
            Gradient.Stop(color: light.opacity(strength), location: 0.78),
            Gradient.Stop(color: light.opacity(0), location: 1),
        ]
        return HomeAuroraBeam()
            .fill(LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom))
            .frame(width: Self.ringWidth + 10, height: Self.ringMiddle + 4)
            .blur(radius: 3)
            .accessibilityHidden(true)
    }

    /// The gold ring the piece stands on: lit for a game under way, a dashed outline for a link
    /// nobody has taken. On your move a second ring widens out of it and fades.
    @ViewBuilder
    private var ring: some View {
        let gold: Color = palette.gold
        if waiting {
            Ellipse()
                .strokeBorder(gold.opacity(0.5), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                .frame(width: Self.ringWidth, height: Self.ringHeight)
                .accessibilityHidden(true)
        } else {
            ZStack {
                Ellipse()
                    .fill(RadialGradient(colors: [gold.opacity(palette.dark ? 0.3 : 0.22), gold.opacity(0)],
                                         center: .center, startRadius: 0, endRadius: Self.ringWidth / 2))
                Ellipse()
                    .strokeBorder(gold.opacity(game.isYourMove ? 1 : 0.85), lineWidth: 1.5)
                    .shadow(color: gold.opacity(palette.dark ? 0.7 : 0.45), radius: game.isYourMove ? 9 : 6)
                if game.isYourMove {
                    Ellipse()
                        .strokeBorder(gold.opacity(0.7), lineWidth: 1)
                        .scaleEffect(breathing ? 1.2 : 1)
                        .opacity(breathing ? 0 : 0.7)
                }
            }
            .frame(width: Self.ringWidth, height: Self.ringHeight)
            .accessibilityHidden(true)
        }
    }

    /// The name, the move and the clock, and whose turn it is in carved capitals.
    private var words: some View {
        let status: Color = {
            if waiting { return palette.ink3 }
            return game.isYourMove ? palette.goldInk : palette.goldInk.opacity(0.8)
        }()
        return VStack(spacing: 0) {
            Text(HomeAuroraGamesShelf.displayName(for: game))
                .font(.system(size: 17.5, weight: .semibold, design: .serif))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(HomeAuroraGamesShelf.rowMeta(for: game))
                .font(.system(size: 11.5))
                .foregroundStyle(palette.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.top, 3)
            Text(game.status.words.uppercased())
                .font(.custom(HomeAuroraArmy.nameFont, size: 9.5))
                .tracking(2.2)
                .foregroundStyle(status)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 8)
        }
        .padding(.horizontal, 8)
    }
}

/// A beam of light: narrow at the top, as wide as its frame at the bottom.
struct HomeAuroraBeam: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.62, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// A piece from the side-on renders, standing alone: drawn so its body (not its picture, and
/// without the shadow baked in beside it) is exactly `height` tall and fills this view, so it can
/// be stood on a line by its foot.
struct HomeAuroraStandingPiece: View {
    let name: String
    /// How tall the piece's body stands, in points.
    let height: CGFloat

    /// Where a side-on render's body sits in its picture when the picture can't be read.
    private static let usualBody = CGRect(x: 0.29, y: 0.4, width: 0.53, height: 0.46)
    private static let usualShape: CGFloat = 560.0 / 760.0

    var body: some View {
        let mask: AlphaMask? = SpriteMasks.shared.mask(named: name)
        let solid: CGRect = mask?.solid ?? Self.usualBody
        let shape: CGFloat = mask.map { CGFloat($0.width) / CGFloat(max($0.height, 1)) } ?? Self.usualShape
        let pictureHeight: CGFloat = height / max(solid.height, 0.05)
        let pictureWidth: CGFloat = pictureHeight * shape
        return Color.clear
            .frame(width: solid.width * pictureWidth, height: height)
            .overlay(alignment: .topLeading) {
                BoardSprite.image(name, onBoard: true)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .frame(width: pictureWidth, height: pictureHeight)
                    .offset(x: -solid.minX * pictureWidth, y: -solid.minY * pictureHeight)
            }
            .accessibilityHidden(true)
    }
}
