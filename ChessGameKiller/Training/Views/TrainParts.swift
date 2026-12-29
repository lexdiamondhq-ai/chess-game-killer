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

    /// Bespoke Conservatory Vitrine studio artwork shown on Learn's hub tiles.
    var vitrineImageName: String {
        switch self {
        case .puzzles: return "LearnVitrinePuzzles"
        case .lessons: return "LearnVitrineLessons"
        case .openings: return "LearnVitrineOpenings"
        case .endgames: return "LearnVitrineEndgames"
        case .calculation: return "LearnVitrineCalculation"
        case .games: return "LearnVitrineChessDNA"
        }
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

/// One door on the hub: a miniature Trophy Hall cylindrical glass vitrine showcasing the
/// door's relic beside its editorial serif title, live status, and due badge.
struct DoorTile: View {
    let door: TrainDoor
    let status: String
    var badge = 0
    let theme: BoardTheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let tileShape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    var body: some View {
        let lines: Int = typeSize.isAccessibilitySize ? 2 : 1
        let rimAccent: Color = theme.glows ? theme.trainingAccent : Color(hex: 0xFFF2D6)
        ZStack(alignment: .topTrailing) {
            HStack(alignment: .center, spacing: 8) {
                Image(door.vitrineImageName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 62, height: 80)
                    .background {
                        // Soft warm overhead halo melting naturally into the smoked glass.
                        RadialGradient(
                            colors: [Color(hex: 0xE8C27A).opacity(0.14), .clear],
                            center: UnitPoint(x: 0.5, y: 0.25),
                            startRadius: 2,
                            endRadius: 40
                        )
                    }
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(door.title)
                        .font(.display(size: 17.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xF5F0E6))
                        .lineLimit(lines)
                        .minimumScaleFactor(0.78)
                    Text(status)
                        .font(.app(.caption))
                        .foregroundStyle(Color(hex: 0xB6B0A6))
                        .lineLimit(2)
                        .minimumScaleFactor(0.82)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, badge > 0 ? 14 : 0)
            }
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .leading)

            if badge > 0 {
                TrainBadge(count: badge, theme: theme)
                    .padding(10)
            }
        }
        .background {
            Self.tileShape
                .fill(LinearGradient(
                    colors: [Color(hex: 0x18191E), Color(hex: 0x0E0F13)],
                    startPoint: .top, endPoint: .bottom
                ))
        }
        .overlay(alignment: .top) {
            Self.tileShape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: rimAccent.opacity(theme.glows ? 0.65 : 0.24), location: 0.0),
                            .init(color: Color.white.opacity(0.08), location: 0.45),
                            .init(color: Color.white.opacity(0.13), location: 1.0),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
                .allowsHitTesting(false)
        }
        .shadow(color: theme.glows ? theme.trainingAccent.opacity(0.22) : Color.black.opacity(0.36), radius: 12, y: 6)
        .contentShape(Self.tileShape)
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
