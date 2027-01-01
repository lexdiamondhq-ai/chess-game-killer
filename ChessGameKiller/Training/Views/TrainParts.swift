import ChessKit
import SwiftUI

// The building blocks of the Train screens: the doors on the hub, the rows on each
// door's own screen, and the screen around them. All drawn on the training glass.

/// The six ways into training from the hub.
enum TrainDoor: String, CaseIterable, Identifiable, Hashable {
    case puzzles, lessons, openings, endgames, calculation, games

    var id: String { rawValue }

    var title: String {
        switch self {
        case .puzzles: return "Puzzles"
        case .lessons: return "Lessons"
        case .openings: return "Openings"
        case .endgames: return "Endgames"
        case .calculation: return "Calculation"
        case .games: return "Chess DNA"
        }
    }

    /// A chess glyph where the app has one, otherwise an SF Symbol of the same weight.
    var symbol: String {
        switch self {
        case .puzzles: return Glyphs.puzzles
        case .lessons: return Glyphs.train
        case .openings: return "book.closed.fill"
        case .endgames: return "flag.checkered"
        case .calculation: return "brain.head.profile.fill"
        case .games: return Glyphs.games
        }
    }

    /// The door's own stone. Puzzles and Lessons wear the stones they wear on Home's tiles.
    var stone: HomeAuroraJewel.Stone {
        switch self {
        case .puzzles: return .amethyst
        case .lessons: return .jade
        case .openings: return .sapphire
        case .endgames: return .ruby
        case .calculation: return .violet
        case .games: return .amber
        }
    }

    /// Editorial corridor eyebrow label shown above each full-width diorama section.
    var corridorNumber: String {
        switch self {
        case .puzzles: return "01 · TACTICS"
        case .lessons: return "02 · MASTERY"
        case .openings: return "03 · REPERTOIRE"
        case .endgames: return "04 · PRECISION"
        case .calculation: return "05 · VISION"
        case .games: return "06 · SIGNATURE"
        }
    }

    /// Edge-feathered 3D diorama artwork displayed along the right side of the Living Corridor.
    var corridorImageName: String {
        switch self {
        case .puzzles: return "LearnCorridorPuzzles"
        case .lessons: return "LearnCorridorLessons"
        case .openings: return "LearnCorridorOpenings"
        case .endgames: return "LearnCorridorEndgames"
        case .calculation: return "LearnCorridorCalculation"
        case .games: return "LearnCorridorChessDNA"
        }
    }

    /// Hammered-gold lateral vine tendril that unfurls rightward from the left spine into this row.
    var tendrilImageName: String {
        switch self {
        case .puzzles, .openings, .endgames: return "LearnVineTendril1"
        case .lessons, .calculation, .games: return "LearnVineTendril2"
        }
    }

    /// How far across this row's picture the vine reaches (a fraction of the picture's width), so its
    /// leafy tip lands on the board, the queen's step or the book (Alex, 2027-01-01: "the line from the
    /// left continues all the way from the left to the right and falls on either the board, the piece,
    /// or the book").
    var tendrilReach: CGFloat {
        switch self {
        case .puzzles: return 0.24
        case .lessons: return 0.27
        case .openings: return 0.24
        case .endgames: return 0.30
        case .calculation: return 0.22
        case .games: return 0.26
        }
    }

    /// How tall the vine is drawn in this row: taller rises higher at its tip.
    var tendrilHeight: CGFloat {
        switch self {
        case .puzzles: return 58
        case .lessons: return 52
        case .openings: return 60
        case .endgames: return 60
        case .calculation: return 56
        case .games: return 54
        }
    }

    /// Zero-based position down the corridor for staggered Vine Unfurl timing.
    var corridorIndex: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }
}

/// A square of color behind an icon, in the accent: lit from above, with a fine rim, so it
/// reads as a small enamel plate and not a flat patch.
struct TrainIcon: View {
    let symbol: String
    let theme: BoardTheme
    var size: CGFloat = 44
    var tint: Color?

    var body: some View {
        let color = tint ?? theme.trainingAccent
        let tile = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        Glyph(name: symbol, size: size * (Glyph.isGlyph(symbol) ? 0.62 : 0.56), weight: .semibold)
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background {
                tile.fill(LinearGradient(colors: [color.opacity(0.24), color.opacity(0.1)],
                                         startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                tile.strokeBorder(LinearGradient(colors: [color.opacity(0.5), color.opacity(0.2)],
                                                 startPoint: .top, endPoint: .bottom),
                                  lineWidth: 0.75)
            }
            .accessibilityHidden(true)
    }
}

/// A small count, like "3" reviews due.
struct TrainBadge: View {
    let count: Int
    let theme: BoardTheme

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.app(.caption, weight: .bold).monospacedDigit())
            .foregroundStyle(theme.screenTone != nil ? Polish.onMetal : Color.black)
            .padding(.horizontal, 7)
            .frame(minWidth: 22, minHeight: 22)
            .background { MainPillFill(gilded: theme.screenTone != nil, plain: theme.trainingAccent) }
            .accessibilityHidden(true)
    }
}

/// Timing and organic motion math for Learn's Living Corridor vine tendrils.
/// Driven directly by `TimelineView` so the sliding width mask, leading spark, and
/// settled living shimmer advance smoothly every frame on iOS 17+.
enum VineUnfurlMotion {
    static let duration: Double = 1.65
    static let shimmerCycle: Double = 5.2
    static let shimmerSweep: Double = 1.6

    /// Top rows wait briefly for the Learn transition to settle, then stagger rightward;
    /// lower scrolled rows start gently the first moment they enter the viewport.
    static func startDelay(for index: Int) -> Double {
        index < 3 ? 0.35 + Double(index) * 0.40 : 0.15
    }

    /// Smooth `easeInOutCubic` reveal fraction `0...1`.
    static func progress(elapsed: Double, delay: Double) -> CGFloat {
        guard elapsed > delay else { return 0 }
        let raw = min(1.0, (elapsed - delay) / duration)
        if raw < 0.5 {
            return CGFloat(4.0 * raw * raw * raw)
        }
        return CGFloat(1.0 - pow(-2.0 * raw + 2.0, 3.0) / 2.0)
    }

    /// Whisper-gentle breathing sway once a tendril settles into its 3D scene.
    static func swayDegrees(elapsed: Double, settled: Bool, index: Int) -> Double {
        guard settled else { return 0 }
        return 0.65 * sin(elapsed * 1.15 + Double(index) * 1.3)
    }

    /// Periodic slow champagne light sweep along a settled tendril (`-0.25...1.25`).
    static func shimmerPosition(elapsed: Double, index: Int) -> CGFloat {
        let phase = (elapsed + Double(index) * 1.1).truncatingRemainder(dividingBy: shimmerCycle)
        guard phase < shimmerSweep else { return -0.4 }
        let t = phase / shimmerSweep
        return CGFloat(-0.25 + 1.50 * t)
    }
}

private struct CorridorRowMinYKey: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}

/// One door in the Living Chessboard Corridor: zero card boxes. A borderless full-width
/// obsidian stage pairing editorial serif typography on the left with edge-feathered 3D
/// diorama art on the right, connected by a hammered-gold tendril that smoothly unfurls
/// rightward from the main left vine spine on open (and gently shimmers/sways once settled).
struct DoorTile: View {
    let door: TrainDoor
    let status: String
    var badge = 0
    let theme: BoardTheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var unfurlStart: Date?

    /// The leafy tip's width for each point of height (LearnVineTip is 170 × 264).
    static let tipAspect: CGFloat = 170.0 / 264.0

    /// The row picture's width as drawn: fit inside 215 × 138, like the Image frame below.
    static func artWidth(_ door: TrainDoor) -> CGFloat {
        guard let size = UIImage(named: door.corridorImageName)?.size, size.height > 0 else { return 215 }
        return min(215, 138 * size.width / size.height)
    }

    /// Where the row picture starts, from the row's left edge (the picture hugs the right edge).
    static func artLeft(_ door: TrainDoor, rowWidth: CGFloat) -> CGFloat {
        rowWidth - artWidth(door)
    }

    var body: some View {
        let accent: Color = theme.glows ? theme.trainingAccent : Color(hex: 0xE8C27A)
        let lines: Int = typeSize.isAccessibilitySize ? 2 : 1
        let delay = VineUnfurlMotion.startDelay(for: door.corridorIndex)

        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { context in
            let elapsed: Double = unfurlStart.map { max(0, context.date.timeIntervalSince($0)) } ?? 0
            let reveal: CGFloat = reduceMotion ? 1.0 : VineUnfurlMotion.progress(elapsed: elapsed, delay: delay)
            let settled = reveal >= 0.99
            let sway = reduceMotion ? 0.0 : VineUnfurlMotion.swayDegrees(elapsed: elapsed, settled: settled, index: door.corridorIndex)
            let shimmer = reduceMotion ? CGFloat(-0.4) : VineUnfurlMotion.shimmerPosition(elapsed: elapsed, index: door.corridorIndex)

            ZStack(alignment: .leading) {
                // Right-side 3D diorama art melting smoothly into #0D0E11 obsidian.
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Image(door.corridorImageName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(maxWidth: 215, maxHeight: 138, alignment: .trailing)
                        .overlay {
                            // Subtle warm wake-up glow as the golden tendril reaches this scene.
                            let wake = Double(max(0, (reveal - 0.70) / 0.30))
                            RadialGradient(
                                colors: [accent.opacity(0.22 * wake), .clear],
                                center: UnitPoint(x: 0.42, y: 0.56),
                                startRadius: 2,
                                endRadius: 96
                            )
                            .blendMode(.plusLighter)
                            .allowsHitTesting(false)
                        }
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 138, maxHeight: 146, alignment: .trailing)

                // Left editorial typography column (clearly spaced beside the hammered-gold vine spine).
                VStack(alignment: .leading, spacing: 4) {
                    Text(door.corridorNumber)
                        .font(.app(.caption2, weight: .semibold))
                        .tracking(1.6)
                        .foregroundStyle(accent.opacity(0.92))
                        .lineLimit(1)

                    Text(door.title)
                        .font(.display(size: 25, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xF5F0E6))
                        .lineLimit(lines)
                        .minimumScaleFactor(0.78)

                    HStack(spacing: 6) {
                        Text(status)
                            .font(.app(.caption))
                            .foregroundStyle(Color(hex: 0xBDB6AA))
                            .lineLimit(2)
                            .minimumScaleFactor(0.84)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(accent.opacity(0.75))
                            .accessibilityHidden(true)
                    }

                    if badge > 0 {
                        Text(door == .games ? (badge == 1 ? "1 to fix" : "\(badge) to fix") : "\(badge) due")
                            .font(.app(.caption2, weight: .bold).monospacedDigit())
                            .foregroundStyle(Polish.onMetal)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background {
                                Capsule()
                                    .fill(LinearGradient(
                                        colors: [Color(hex: 0xF6DFA2), Color(hex: 0xC99F52)],
                                        startPoint: .top, endPoint: .bottom
                                    ))
                            }
                            .padding(.top, 2)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.leading, 48)
                .padding(.trailing, 152)
                .padding(.top, 14)
                .padding(.bottom, 30)
                .frame(maxWidth: .infinity, minHeight: 144, alignment: .leading)

                // Hammered-gold lateral vine tendril growing rightward out of the main left spine.
                GeometryReader { geo in
                    // The vine runs from the left spine to where its tip lands on this row's picture.
                    let tendrilHeight = door.tendrilHeight
                    let tipWidth = tendrilHeight * Self.tipAspect
                    let tendrilWidth = max(tipWidth + 40, Self.artLeft(door, rowWidth: geo.size.width)
                        + Self.artWidth(door) * door.tendrilReach - 22)
                    let solidW = max(0, tendrilWidth * reveal - 18)
                    let featherW: CGFloat = reveal > 0.005 ? 24 : 0
                    let sparkX = max(8, tendrilWidth * reveal - 4)
                    let sparkY = Double(tendrilHeight) - 6.0 - Double(tendrilHeight) * 0.6 * pow(Double(reveal), 6)

                    ZStack(alignment: .bottomLeading) {
                        ZStack(alignment: .bottomLeading) {
                            // A long stem that stretches across, then the leafy tip at its true shape.
                            HStack(spacing: -1) {
                                Image("LearnVineStem")
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: tendrilWidth - tipWidth + 1, height: tendrilHeight)
                                Image("LearnVineTip")
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: tipWidth, height: tendrilHeight)
                            }
                            .frame(width: tendrilWidth, height: tendrilHeight, alignment: .bottomLeading)
                                .overlay {
                                    // Periodic golden sheen pulse traveling along the settled tendril.
                                    if settled, !reduceMotion, shimmer > -0.25 {
                                        GeometryReader { sheenGeo in
                                            Rectangle()
                                                .fill(LinearGradient(
                                                    colors: [.clear, Color(hex: 0xFFF3CA).opacity(0.65), .clear],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                ))
                                                .frame(width: 48)
                                                .offset(x: sheenGeo.size.width * shimmer - 24)
                                                .blendMode(.plusLighter)
                                        }
                                        .mask {
                                            HStack(spacing: -1) {
                                                Image("LearnVineStem").resizable()
                                                    .frame(width: tendrilWidth - tipWidth + 1)
                                                Image("LearnVineTip").resizable()
                                                    .frame(width: tipWidth)
                                            }
                                        }
                                    }
                                }
                                .mask(alignment: .leading) {
                                    // Sliding frame-width mask (animates every tick inside TimelineView).
                                    HStack(spacing: 0) {
                                        Rectangle()
                                            .frame(width: solidW)
                                        LinearGradient(
                                            colors: [.white, .clear],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                        .frame(width: featherW)
                                    }
                                    .frame(maxHeight: .infinity)
                                }
                        }
                        .rotationEffect(.degrees(sway), anchor: .leading)

                        // Warm molten-gold leading spark while the tendril actively grows rightward.
                        if !reduceMotion, reveal > 0.02, reveal < 0.985 {
                            Circle()
                                .fill(RadialGradient(
                                    colors: [Color(hex: 0xFFF8DC), accent.opacity(0.75), .clear],
                                    center: .center, startRadius: 1, endRadius: 13
                                ))
                                .frame(width: 26, height: 26)
                                .position(x: sparkX, y: sparkY)
                                .blendMode(.plusLighter)
                        }
                    }
                    .frame(width: tendrilWidth, height: tendrilHeight, alignment: .bottomLeading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, 22)
                    .padding(.bottom, 2)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 144, alignment: .leading)
        .background {
            // iOS 17-safe viewport visibility check so scrolled rows (04–06) unfurl on entry.
            GeometryReader { geo in
                Color.clear
                    .preference(key: CorridorRowMinYKey.self, value: geo.frame(in: .global).minY)
            }
        }
        .onPreferenceChange(CorridorRowMinYKey.self) { minY in
            guard unfurlStart == nil, door.corridorIndex >= 3 else { return }
            let screenH = UIScreen.main.bounds.height
            if minY < screenH - 12 {
                unfurlStart = Date()
            }
        }
        .contentShape(Rectangle())
        .onAppear {
            if door.corridorIndex < 3, unfurlStart == nil {
                unfurlStart = Date()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(door.title). \(status)\(badge > 0 ? ". \(badge) due" : "")")
        .accessibilityAddTraits(.isButton)
    }
}

/// A row on a door's screen: what it is, one line on why it helps, and where the player stands.
struct TrainRow: View {
    let symbol: String
    let title: String
    let detail: String
    var value: String?
    var badge = 0
    var tint: Color?
    let theme: BoardTheme

    var body: some View {
        HStack(spacing: 14) {
            TrainIcon(symbol: symbol, theme: theme, size: 44, tint: tint)
            VStack(alignment: .leading, spacing: 3) {
                heading
                Text(detail)
                    .font(.app(.subheadline))
                    .foregroundStyle(.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if badge > 0 {
                TrainBadge(count: badge, theme: theme)
            }
            Image(systemName: "chevron.right")
                .font(.app(.caption, weight: .bold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(16)
        .trainingCard(theme)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// The row's name, with where the player stands at the far end of its line. That note had a
    /// column of its own, which squeezed the words under the name into four and six short lines.
    @ViewBuilder
    private var heading: some View {
        if let value {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    name.lineLimit(1)
                    Spacer(minLength: 0)
                    standing(value)
                }
                // Too wide for one line, in large type: the note goes under the name.
                VStack(alignment: .leading, spacing: 3) {
                    name
                    standing(value)
                }
            }
        } else {
            name
        }
    }

    private var name: some View {
        Text(title)
            .font(.display(.headline, weight: .semibold))
            .foregroundStyle(.primary)
    }

    private func standing(_ value: String) -> some View {
        Text(value)
            .font(.app(.subheadline, weight: .semibold).monospacedDigit())
            .foregroundStyle(.quiet)
            .lineLimit(1)
            .fixedSize()
    }
}

/// A heading above a group of rows: carved gold capitals and a fine rule (`SectionLabel`).
struct TrainSectionTitle: View {
    let text: String
    /// A quiet note at the far end ("won, drawn, lost").
    var note: String? = nil

    var body: some View {
        SectionLabel(text: text, note: note)
            .padding(.horizontal, 4)
            .padding(.top, 12)
            .padding(.bottom, 1)
    }
}

/// A door's own screen: a large title over the board's backdrop, one short line on
/// what's here, then the rows.
struct TrainScreen<Content: View>: View {
    let theme: BoardTheme
    let title: String
    var intro: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let intro {
                    Text(intro)
                        .font(.app(.subheadline))
                        .foregroundStyle(Color.quietInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 4)
                }
                content()
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 32)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { TrainingBackdrop(theme: theme) }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
    }
}

/// The streak, as a flame and a number.
struct StreakPill: View {
    let streak: Int
    let theme: BoardTheme

    var body: some View {
        let color = theme.streakFlame
        HStack(spacing: 5) {
            Image(systemName: "flame.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(streak > 0 ? color : Color.secondary.opacity(0.6))
                .symbolEffect(.bounce, value: streak)
            Text("\(streak)")
                .font(.app(.headline).monospacedDigit())
            Text(streak == 1 ? "day" : "days")
                .font(.app(.footnote))
                .foregroundStyle(.quiet)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .glassPane(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Training streak: \(streak) \(streak == 1 ? "day" : "days")")
    }
}
