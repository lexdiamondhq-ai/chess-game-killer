import SwiftUI
import UIKit

/// A rival's own page (Alex picked "Rivals with souls", 2026-11-28): his picture, how he plays
/// (four dials like Chess DNA's, and three habits), what he remembers of the last game, the
/// three marks to earn against him, and a gold button that starts the game. It is always night
/// here, as in the rivals' hall.
struct RivalPage: View {
    let level: MatchController.Level
    /// The saved games, newest first: what he remembers, and the record against him.
    let games: [SavedGame]
    let ladder: RivalLadder
    /// Starts the game. Nil while he is locked: the button says who to beat first.
    let play: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    private static let gold = Color(hex: 0xE8C27A)
    private static let paleGold = Color(hex: 0xF3DDA8)
    private static let ink = Color(hex: 0x0B0A09)
    /// How far above the button the page fades away.
    private static let fade: CGFloat = 18

    /// The scroll view's own space, to tell how far the picture has gone up.
    private static let pageSpace = "rival-page"
    /// How dark the band behind the close button is: nothing over the picture, full once the
    /// words reach it.
    @State private var topBand = 0.0

    /// The band comes in over the last of the picture, so it is whole before the page's words
    /// reach the close button. `heroTop` is the picture's top edge in the scroll view: 0 at
    /// rest, negative once scrolled.
    static func topBandOpacity(heroTop: CGFloat) -> Double {
        let start = heroHeight - 190
        let length: CGFloat = 70
        return Double(min(1, max(0, (-heroTop - start) / length)))
    }

    private var rival: Rival { level.rival }
    private var film: RivalFilm { RivalFilm.of(level) }
    private var character: RivalCharacter { level.character }
    private var memory: RivalMemory? { RivalMemory.of(level, in: games) }
    private var marks: Set<RivalMark> { RivalMarks.earned(level, ladder: ladder) }

    var body: some View {
        // The close button keeps to the safe area; the picture runs up under it. Once the page
        // is scrolled, a dark band stands behind the button and the clock, and the words slip
        // under it.
        ZStack(alignment: .topLeading) {
            page
            topBandView
            closeButton
        }
        .background(Self.ink.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { playButton }
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .presentationBackground(Self.ink)
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 0) {
                    title
                    section("How he plays") {
                        VStack(spacing: 14) {
                            ForEach(character.dials) { dial in
                                RivalDialBar(dial: dial)
                            }
                        }
                        habits.padding(.top, 16)
                    }
                    section("You and him") {
                        remembers
                    }
                    section("Three marks to earn", note: "\(marks.count) of \(RivalMark.allCases.count)") {
                        // The three stand as tall as the one with the most words.
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(RivalMark.allCases) { mark in
                                RivalMarkTile(mark: mark, earned: marks.contains(mark))
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        // What the two harder marks ask for, said once and plainly.
                        Text("No help means hints off, no move taken back and none from the coach. A piece goes on the line on New Game.")
                            .font(.app(.caption))
                            .foregroundStyle(.white.opacity(0.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 20)
            }
        }
        .scrollIndicators(.hidden)
        .coordinateSpace(.named(Self.pageSpace))
        .ignoresSafeArea(edges: .top)
    }

    /// The page's dark, solid behind the close button and up through the clock, then fading
    /// into the page.
    private var topBandView: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 58)
                .background(Self.ink.ignoresSafeArea(edges: .top))
            LinearGradient(colors: [Self.ink, Self.ink.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 26)
        }
        .frame(maxWidth: .infinity)
        .opacity(topBand)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: The picture

    /// How tall the picture stands, and how far it slides down the still. The faces sit about a
    /// third of the way down each still, so a short window kept them under the fade (Alex,
    /// 2026-12-10: "Make this so you can see more of the king"). Taller and a little lower shows
    /// the Ashen King's face and crown with the dragon still above him, and every other rival's face.
    private static let heroHeight: CGFloat = 400
    private static let heroLift: CGFloat = 55

    /// The last frame of his film, fading into the page.
    private var hero: some View {
        Color.clear
            .frame(height: Self.heroHeight)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .top) {
                if let image = film.cardImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .offset(y: -Self.heroLift)
                        .frame(maxWidth: .infinity, maxHeight: Self.heroHeight, alignment: .top)
                        .clipped()
                }
            }
            .overlay {
                LinearGradient(stops: [.init(color: .clear, location: 0.45),
                                       .init(color: Self.ink.opacity(0.85), location: 0.86),
                                       .init(color: Self.ink, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .clipped()
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .onChange(of: Self.topBandOpacity(heroTop: proxy.frame(in: .named(Self.pageSpace)).minY),
                                  initial: true) { _, opacity in
                            topBand = opacity
                        }
                }
            }
            .accessibilityHidden(true)
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("RANK \(film.numeral)  ·  \(rival.elo.uppercased())")
                .font(.app(size: 11, weight: .bold).monospacedDigit())
                .tracking(2.2)
                .foregroundStyle(Self.gold)
            Text(rival.name.uppercased())
                .font(.custom(HomeCarvingFont.plain, size: 30, relativeTo: .title))
                .tracking(1.5)
                .foregroundStyle(LinearGradient(colors: [Self.paleGold, Self.gold], startPoint: .top, endPoint: .bottom))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text(film.lore)
                .font(.system(size: 16, weight: .regular, design: .serif))
                .italic()
                .foregroundStyle(.white.opacity(0.74))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, -34)
        .accessibilityElement(children: .combine)
        // One element stands for the page, so a tap test can tell it has opened.
        .accessibilityIdentifier("rival-page")
    }

    private func section<Content: View>(_ name: String, note: String? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                // The name is said whole: it takes the room it needs first, and the rule beside it
                // takes what is left. Shared out evenly, a long name was cut short with dots.
                Text(name.uppercased())
                    .font(.carved(12))
                    .tracking(1.6)
                    .foregroundStyle(Self.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)
                Rectangle()
                    .fill(LinearGradient(colors: [Self.gold.opacity(0.5), Self.gold.opacity(0)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(minWidth: 8, maxWidth: .infinity)
                    .frame(height: 1)
                    .accessibilityHidden(true)
                if let note {
                    Text(note)
                        .font(.app(.caption, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            content()
        }
        .padding(.top, 26)
    }

    // MARK: How he plays

    private var habits: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(character.habits, id: \.self) { habit in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "diamond.fill")
                        .font(.system(size: 6))
                        .foregroundStyle(Self.gold)
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                        .accessibilityHidden(true)
                    Text(habit)
                        .font(.app(.subheadline))
                        .foregroundStyle(.white.opacity(0.86))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: You and him

    /// His own words about the last game, and the record. Before a first game, what is to come.
    private var remembers: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            Text(memory == nil ? "He does not know you yet." : "He remembers.")
                .font(.app(.subheadline, weight: .semibold))
                .foregroundStyle(.white)
            Text(memoryLine)
                .font(.system(size: 16, weight: .regular, design: .serif))
                .italic()
                .foregroundStyle(.white.opacity(0.74))
                .fixedSize(horizontal: false, vertical: true)
            if let record {
                Text(record)
                    .font(.app(.caption, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(.white.opacity(0.05)))
        .overlay(shape.strokeBorder(Self.gold.opacity(0.22), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// The first of his lines about the last game, as he will greet the next one.
    private var memoryLine: String {
        guard let memory, let line = RivalVoice.greeting(for: level, after: memory, pick: 0) else {
            return "Play him once, and he will not forget it."
        }
        return "\u{201C}\(line)\u{201D}"
    }

    /// "You 2 · Him 5 · Drawn 1", from the games still saved. Nil before a first game.
    private var record: String? {
        let played = games.filter {
            $0.level == level.rawValue && !$0.isImported && !$0.isPractice && $0.result != .unfinished
        }
        guard !played.isEmpty else { return nil }
        let won = played.filter { $0.result == .win }.count
        let lost = played.filter { $0.result == .loss }.count
        let drawn = played.count - won - lost
        var parts = ["You \(won)", "Him \(lost)"]
        if drawn > 0 { parts.append("Drawn \(drawn)") }
        return parts.joined(separator: "  ·  ")
    }

    // MARK: Buttons

    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .padding(.leading, 16)
        .padding(.top, 10)
        .accessibilityLabel("Close")
        .accessibilityIdentifier("rival-page-close")
    }

    @ViewBuilder
    private var playButton: some View {
        Group {
            if let play {
                Button(action: play) {
                    Label("Play \(rival.name.lowercasedFirstWord)", systemImage: "play.fill")
                        .font(.app(size: 16, weight: .semibold))
                        .foregroundStyle(Polish.onMetal)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        // The app's gold button, lit as in a dark room.
                        .background {
                            PolishedFill(shape: Capsule())
                                .environment(\.polishMetal, nil)
                                .environment(\.colorScheme, .dark)
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(HomeStagePress())
                .accessibilityIdentifier("rival-page-play")
            } else {
                let words = RivalLadder.lockWords(level, beat: (film.previous?.name ?? "the rival before").lowercasedFirstWord)
                Label(words, systemImage: "lock.fill")
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(.white.opacity(0.06)))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))
                    .accessibilityLabel("Locked. \(words).")
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, Self.fade)
        .padding(.bottom, 8)
        .background {
            // The page fades out just above the button and is gone behind it, so its words
            // never show through the button or under it. A drag that starts here still
            // scrolls the page.
            VStack(spacing: 0) {
                LinearGradient(colors: [Self.ink.opacity(0), Self.ink], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.fade)
                Self.ink
            }
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }
}

/// One of his four dials: its name, one word for where it sits, and the needle on its track.
struct RivalDialBar: View {
    let dial: RivalCharacter.Dial

    private static let gold = Color(hex: 0xE8C27A)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(dial.name)
                    .font(.app(.subheadline, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Text(dial.word)
                    .font(.app(.caption, weight: .bold))
                    .foregroundStyle(Self.gold)
                    .lineLimit(1)
            }
            GeometryReader { geo in
                let width: CGFloat = geo.size.width
                let dot: CGFloat = 12
                let x: CGFloat = (width - dot) * CGFloat(min(max(dial.amount, 0), 1))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.12))
                        .frame(height: 4)
                    Capsule()
                        .fill(LinearGradient(colors: [Self.gold.opacity(0.35), Self.gold],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: x + dot / 2, height: 4)
                    Circle()
                        .fill(Self.gold)
                        .frame(width: dot, height: dot)
                        .shadow(color: Self.gold.opacity(0.5), radius: 4)
                        .offset(x: x)
                }
                .frame(height: dot)
            }
            .frame(height: 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(dial.name): \(dial.word)")
    }
}

/// One of the three marks: a crown, gold once it is earned, over what it takes.
struct RivalMarkTile: View {
    let mark: RivalMark
    let earned: Bool

    private static let gold = Color(hex: 0xE8C27A)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 8) {
            Image(systemName: earned ? "crown.fill" : "crown")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(earned ? Self.gold : .white.opacity(0.4))
                .frame(height: 24)
            Text(earned ? mark.done : mark.task)
                .font(.app(.caption, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(earned ? 0.92 : 0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 104, maxHeight: .infinity, alignment: .top)
        .background(shape.fill(.white.opacity(earned ? 0.07 : 0.04)))
        .overlay(shape.strokeBorder(Self.gold.opacity(earned ? 0.5 : 0.14), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(earned ? "Earned: \(mark.done)" : "Not earned yet: \(mark.task)")
    }
}

/// The three marks in a row, small: gold crowns for the ones earned.
struct RivalMarkCrowns: View {
    let earned: Set<RivalMark>
    var size: CGFloat = 12
    /// The color of a crown not earned yet.
    var dim: Color = Color.primary.opacity(0.28)
    var gold: Color = Color(hex: 0xE8C27A)

    var body: some View {
        HStack(spacing: size * 0.3) {
            ForEach(RivalMark.allCases) { mark in
                Image(systemName: earned.contains(mark) ? "crown.fill" : "crown")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(earned.contains(mark) ? gold : dim)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(earned.count) of \(RivalMark.allCases.count) marks earned")
    }
}
