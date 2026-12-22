import SwiftUI

/// Your Chess DNA on Home: a black card edged in gold, the same by day and by night, with your
/// style, your four habits as scores, your weapon and your leak, and at the right the app's own
/// knight with your DNA strands turning round him. A tap opens the Chess DNA page.
///
/// Alex sent a recording of the look (2026-12-22: "I want it like this, but I want you to place in
/// the DNA strands around it") and picked "Around the knight": two strands climb round him as real
/// DNA does, with a green step for the weapon and an orange one for the leak.
///
/// Until enough games are read to name a style, the strands have climbed only part of the way:
/// half of it before the first game, then a step higher with every game long enough to read. At
/// eight they stand complete.
struct HomeAuroraDNA: View {
    let dna: ChessDNA
    let palette: HomeAuroraPalette
    let action: () -> Void

    private static let ivory = Color(hex: 0xF6F0E4)
    private static let gold = Color(hex: 0xE3BD72)
    private static let nameGold = LinearGradient(stops: [
        .init(color: Color(hex: 0xFBEEC6), location: 0),
        .init(color: Color(hex: 0xE9C988), location: 0.55),
        .init(color: Color(hex: 0xCF9F51), location: 1),
    ], startPoint: .leading, endPoint: .trailing)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let hasChips: Bool = dna.weapon != nil || dna.leak != nil
        Button(action: { DNATapProbe.note("ACTION"); action() }) {
            VStack(alignment: .leading, spacing: 0) {
                DNACardSplit {
                    if let style = dna.style {
                        named(style)
                    } else {
                        reading
                    }
                    DNAKnight(strands: strands, style: dna.style)
                }
                if hasChips {
                    chips
                        .padding(.horizontal, DNACardSplit.side)
                }
                more
                    .padding(.top, hasChips ? 11 : 0)
                    .padding(.horizontal, DNACardSplit.side)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { ground(shape).allowsHitTesting(false) }
            .overlay { edge(shape).allowsHitTesting(false) }
            .contentShape(shape)
        }
        .buttonStyle(HomeStagePress())
        .onAppear { DNATapProbe.start() }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens your Chess DNA")
        .accessibilityIdentifier("home.chessDNA")
    }

    /// How high the strands stand and which steps are lit.
    private var strands: DNAStrands {
        DNAStrands(grown: Self.grown(games: dna.gamesCounted, named: dna.hasStyle),
                   weapon: dna.weapon != nil, leak: dna.leak != nil)
    }

    /// One step for every game read, on top of those that stand there before the first. The last
    /// one waits for the style's name.
    static func grown(games: Int, named: Bool) -> Float {
        guard !named else { return 1 }
        let missing: Int = max(ChessDNA.gamesForStyle - games, 1)
        return DNAHelix.grown(steps: DNAHelix.steps.count - missing)
    }

    /// A habit's place among real players (0 to 1) as a score out of 100, never the ends.
    static func score(_ place: Double) -> Int {
        min(max(Int((place * 100).rounded()), 1), 99)
    }

    // MARK: The words

    private func named(_ style: ChessDNA.Style) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            eyebrow("Your style")
            Text(style.title)
                .font(.custom(GildedKnightOpening.titleFont, fixedSize: 34))
                .foregroundStyle(Self.nameGold)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .padding(.bottom, 1.5)
            sentence(style.inShort)
            VStack(spacing: 7.5) {
                ForEach(dna.traits) { slider($0) }
            }
            .padding(.top, 11)
            .padding(.trailing, 4)
        }
    }

    /// Before the style has a name: what it is waiting for, and a tick for every game read so far.
    private var reading: some View {
        let games: Int = min(dna.gamesCounted, ChessDNA.gamesForStyle)
        return VStack(alignment: .leading, spacing: 0) {
            eyebrow("Still reading you")
            Text("Your style, named")
                .font(.custom(GildedKnightOpening.titleFont, fixedSize: 27))
                .foregroundStyle(Self.nameGold)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 3)
            sentence("\(dna.styleWait) and \(Coach.current.name) will read how you play.")
            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    label("Games read")
                    Spacer(minLength: 4)
                    number("\(games) of \(ChessDNA.gamesForStyle)")
                }
                HStack(spacing: 5) {
                    ForEach(0..<ChessDNA.gamesForStyle, id: \.self) { index in
                        Capsule()
                            .fill(index < games ? AnyShapeStyle(HomeAuroraJewel.gold) : AnyShapeStyle(Self.ivory.opacity(0.14)))
                            .frame(height: 3.5)
                            .shadow(color: Self.gold.opacity(index < games ? 0.45 : 0), radius: 3)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.top, 14)
            .padding(.trailing, 4)
        }
    }

    private func eyebrow(_ words: String) -> some View {
        Text(words.uppercased())
            .font(.app(size: 10, weight: .bold))
            .tracking(1.5)
            .foregroundStyle(Self.gold)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityLabel(words)
    }

    private func sentence(_ words: String) -> some View {
        Text(words)
            .font(.app(size: 12.5))
            .lineSpacing(1)
            .foregroundStyle(Self.ivory.opacity(0.86))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func label(_ words: String) -> some View {
        Text(words)
            .font(.app(size: 12.5, weight: .medium))
            .foregroundStyle(Self.ivory)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
    }

    private func number(_ words: String) -> some View {
        Text(words)
            .font(.app(size: 12.5, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(Self.gold)
            .lineLimit(1)
            .fixedSize()
    }

    // MARK: The habits

    /// One habit: its name, its score, and a fine gold line up to a small gold diamond. A habit
    /// there is too little to judge yet shows a question mark, its diamond dim in the middle.
    private func slider(_ trait: ChessDNA.Trait) -> some View {
        let score: Int? = trait.value.map(Self.score)
        return VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                label(trait.kind.title)
                Spacer(minLength: 4)
                number(score.map { "\($0)" } ?? "?")
            }
            .frame(height: 14)
            track(score)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(score.map { "\(trait.kind.title): \($0) of 100, \(trait.word)" } ?? "\(trait.kind.title): \(trait.word)")
    }

    private func track(_ score: Int?) -> some View {
        GeometryReader { geo in
            let reach: CGFloat = geo.size.width * CGFloat(score ?? 50) / 100
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Self.ivory.opacity(0.12))
                    .frame(height: 1.2)
                if score != nil {
                    Capsule()
                        .fill(LinearGradient(colors: [Color(hex: 0x966A2C).opacity(0.55), Color(hex: 0xE9C988)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: reach, height: 2.2)
                }
                RoundedRectangle(cornerRadius: 1)
                    .fill(LinearGradient(colors: [Color(hex: 0xFDF1CD), Color(hex: 0xD9AE5C)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 7, height: 7)
                    .rotationEffect(.degrees(45))
                    .shadow(color: Color(hex: 0xE8C27A).opacity(0.75), radius: 3)
                    .offset(x: reach - 3.5)
                    .opacity(score == nil ? 0.3 : 1)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 9)
    }

    // MARK: Weapon and leak

    private var chips: some View {
        DNAChipPair {
            if let weapon = dna.weapon {
                chip("Weapon", weapon.title, ink: Color(hex: 0x7FDCA4), rim: Color(hex: 0x62C48C),
                     fill: [Color(hex: 0x225C3E).opacity(0.62), Color(hex: 0x0E2C1E).opacity(0.66)])
            }
            if let leak = dna.leak {
                chip("Leak", leak.headline, ink: Color(hex: 0xF3987A), rim: Color(hex: 0xE88064),
                     fill: [Color(hex: 0x7A2E22).opacity(0.6), Color(hex: 0x381410).opacity(0.66)])
            }
        }
    }

    private func chip(_ name: String, _ title: String, ink: Color, rim: Color, fill: [Color]) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(ink)
                    .frame(width: 6, height: 6)
                    .shadow(color: ink, radius: 3.5)
                Text(name.uppercased())
                    .font(.app(size: 9.5, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(ink)
                    .accessibilityLabel(name)
            }
            Text(title)
                .font(.app(size: 13, weight: .medium))
                .foregroundStyle(Color(hex: 0xFBF6EA))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(EdgeInsets(top: 8, leading: 11, bottom: 10, trailing: 11))
        // Both chips one size, however many lines each one's words take.
        .dnaChipFrame()
        .background(shape.fill(LinearGradient(colors: fill, startPoint: .top, endPoint: .bottom)))
        .overlay(shape.strokeBorder(rim.opacity(0.42), lineWidth: 0.8))
    }

    /// Where a tap leads. VoiceOver hears it as the card's hint instead.
    private var more: some View {
        HStack {
            Text("See your Chess DNA")
                .font(.app(size: 12.5, weight: .semibold))
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
        }
        .foregroundStyle(Self.gold)
        .frame(height: 38)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Self.ivory.opacity(0.16))
                .frame(height: 0.8)
        }
        .accessibilityHidden(true)
    }

    // MARK: The card itself

    /// Warm black, lit from behind the knight.
    private func ground(_ shape: RoundedRectangle) -> some View {
        let black = LinearGradient(stops: [
            .init(color: Color(hex: 0x1D1B1A), location: 0),
            .init(color: Color(hex: 0x121112), location: 0.52),
            .init(color: Color(hex: 0x070709), location: 1),
        ], startPoint: .top, endPoint: .bottom)
        // The card with a style is taller, its lower third the weapon and the leak.
        let behindHim = UnitPoint(x: 0.75, y: dna.hasStyle ? 0.34 : 0.42)
        let light = EllipticalGradient(stops: [
            .init(color: Color(hex: 0xC48638).opacity(0.36), location: 0),
            .init(color: Color(hex: 0x78481A).opacity(0.14), location: 0.5),
            .init(color: Color(hex: 0x78481A).opacity(0), location: 0.8),
        ], center: behindHim, startRadiusFraction: 0, endRadiusFraction: 0.56)
        return Group {
            if palette.dark {
                // On the dark page a soft gold light, not a shadow, sets it off.
                shape.fill(black)
                    .shadow(color: palette.gold.opacity(0.24), radius: 18)
            } else {
                shape.fill(black)
                    .shadow(color: Color(hex: 0x32220C).opacity(0.3), radius: 7.5, y: 7)
                    .shadow(color: Color(hex: 0x281A08).opacity(0.2), radius: 3, y: 2)
            }
        }
        .overlay { shape.fill(light) }
    }

    /// A gold edge, and a fine second line just outside it ("Lift", which Alex picked on
    /// 2026-12-13: "I want DNA to stand out more").
    private func edge(_ shape: RoundedRectangle) -> some View {
        let gold = LinearGradient(stops: [
            .init(color: Color(hex: 0xF7E2A8), location: 0),
            .init(color: Color(hex: 0xD9AE5C), location: 0.42),
            .init(color: Color(hex: 0x8F6326), location: 0.7),
            .init(color: Color(hex: 0xE6C078), location: 1),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        return shape.strokeBorder(gold, lineWidth: 1.3)
            .overlay {
                RoundedRectangle(cornerRadius: 29, style: .continuous)
                    .strokeBorder(palette.gold.opacity(palette.dark ? 0.32 : 0.5), lineWidth: 0.75)
                    .padding(-5)
            }
    }
}

/// The words down the card's left side and the knight on its right. He takes the room the words
/// leave, so he grows and shrinks with the phone and the strands never touch a word.
struct DNACardSplit: Layout {
    /// The card's margin at the sides, and over its first line.
    static let side: CGFloat = 15
    static let head: CGFloat = 16
    /// The gap under the words, which the knight's picture may reach into.
    static let foot: CGFloat = 11.5
    /// With few words to say, the card still gives him room to stand.
    static let least: CGFloat = 228

    /// How wide the sliders are on a card this wide: a little under half of it. The sentence over
    /// them may run 4 points further.
    static func column(_ width: CGFloat) -> CGFloat {
        min(max(width * 0.454, 128), 186)
    }

    /// Where the knight's picture stands on a card this wide whose upper part is this tall.
    static func picture(width: CGFloat, height: CGFloat) -> CGRect {
        let left: CGFloat = side + column(width) + 4
        let room: CGFloat = width - 3 - left
        // Across, the strands need a little over six tenths of the picture's height, and some air.
        let tall: CGFloat = max(min((room - 22) / 0.632, height - 3), 1)
        return CGRect(x: left, y: ((height - tall) / 2).rounded(), width: room, height: tall)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width: CGFloat = proposal.width ?? 370
        guard let words = subviews.first else { return CGSize(width: width, height: Self.least) }
        let tall: CGFloat = words.sizeThatFits(Self.wordsRoom(width)).height
        return CGSize(width: width, height: max(Self.head + tall + Self.foot, Self.least))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        // Few words stand level with him, not up in the corner.
        let tall: CGFloat = subviews[0].sizeThatFits(Self.wordsRoom(bounds.width)).height
        let spare: CGFloat = max(bounds.height - Self.head - tall - Self.foot, 0)
        subviews[0].place(at: CGPoint(x: bounds.minX + Self.side, y: bounds.minY + Self.head + (spare / 2).rounded(.down)),
                          proposal: Self.wordsRoom(bounds.width))
        let picture: CGRect = Self.picture(width: bounds.width, height: bounds.height)
        subviews[1].place(at: CGPoint(x: bounds.minX + picture.minX, y: bounds.minY + picture.minY),
                          proposal: ProposedViewSize(picture.size))
    }

    private static func wordsRoom(_ width: CGFloat) -> ProposedViewSize {
        ProposedViewSize(width: column(width) + 4, height: nil)
    }
}
