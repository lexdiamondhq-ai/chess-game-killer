import ChessKit
import SwiftUI

/// Your army in Rooms (moved off the Aurora home, Alex 2026-11-24), as one slim strip (Alex's picks, 2026-11-12: "A and
/// C together", then "move the Army to the bottom ... more of a rectangle", then B, the slim
/// strip). The champion, your most experienced piece, stands small on its stone base beside its
/// name carved in Cinzel (gold once it is a Legend) and its rank; at the end, the gold button for
/// the army's job today (free a held piece, or help one to its next rank). Nothing glows (Alex,
/// 2026-11-11). A tap anywhere else opens the army, where the quest's words, the bars and all
/// sixteen pieces are. Before the army has played, one of each piece stands there instead.
struct HomeAuroraArmy: View {
    let army: ArmyStore
    let color: Piece.Color
    let pieceTheme: BoardTheme
    /// The rival up next, for a quest that only needs a win.
    let nextRival: MatchController.Level
    let palette: HomeAuroraPalette
    let open: () -> Void
    let play: (MatchController.Level) -> Void

    static let nameFont = "Cinzel-Bold"

    /// How long the army has been together, once it has played.
    static func note(_ army: ArmyStore) -> String? {
        let games: Int = army.gamesPlayed
        guard games > 0 else { return nil }
        return games == 1 ? "1 game together" : "\(games) games together"
    }

    /// The same count, short, for the Rooms panel: beside the YOUR ARMY title there is only room
    /// for "41 games" ("41 games together" was cut to "41 games toge...", 2026-12-30).
    static func shortNote(_ army: ArmyStore) -> String? {
        let games: Int = army.gamesPlayed
        guard games > 0 else { return nil }
        return games == 1 ? "1 game" : "\(games) games"
    }

    var body: some View {
        let champion: ArmySlot? = army.champion
        let quest: ArmyQuest? = ArmyQuest.of(army, next: nextRival)
        // Not one big button: the quest's own button sits inside it, and a button inside a
        // button's label is not reliable. A tap anywhere else opens the army.
        return asOneButton(content(champion: champion, quest: quest), champion: champion, quest: quest)
    }

    /// VoiceOver hears the card as one button that opens the army, with the quest as an action.
    private func asOneButton(_ card: some View, champion: ArmySlot?, quest: ArmyQuest?) -> some View {
        let value: String = spoken(champion: champion, quest: quest)
        let questWords: String = quest.map { $0.button(army) } ?? "Open your army"
        let questRival: MatchController.Level? = quest?.rival
        let tapped: () -> Void = open
        let played: (MatchController.Level) -> Void = play
        let questAction: () -> Void = {
            if let questRival { played(questRival) } else { tapped() }
        }
        return card
            .onTapGesture(perform: tapped)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Your army"))
            .accessibilityValue(Text(value))
            .accessibilityHint(Text("Opens your army"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, tapped)
            .accessibilityAction(named: Text(questWords), questAction)
    }

    private func content(champion: ArmySlot?, quest: ArmyQuest?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Group {
            if let champion {
                HStack(alignment: .center, spacing: 12) {
                    figure(champion)
                    words(champion)
                    if let quest {
                        questButton(quest)
                    }
                }
            } else {
                muster(quest)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .clipShape(shape)
        .auroraCard(shape, palette: palette)
        .contentShape(shape)
    }

    // MARK: Before the first game

    static let freshTitle = "Sixteen pieces, each with a memory"
    static let freshLine = "Play a rival and they start earning names."

    /// A fresh army: one of each piece in line on a soft gold floor, from the pawn up to the
    /// king, over what they are (Alex's pick A, 2026-12-22; it was one grey sentence).
    private func muster(_ quest: ArmyQuest?) -> some View {
        let kinds: [Piece.Kind] = [.pawn, .rook, .knight, .bishop, .queen, .king]
        let floor = LinearGradient(colors: [palette.gold.opacity(0), palette.gold.opacity(0.34), palette.gold.opacity(0)],
                                   startPoint: .leading, endPoint: .trailing)
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 0) {
                ForEach(kinds, id: \.self) { kind in
                    PieceImage(piece: Piece(kind, color: color, square: .e1), theme: pieceTheme, size: 55)
                        .frame(maxWidth: .infinity)
                }
            }
            .background(alignment: .bottom) {
                Ellipse().fill(floor).frame(height: 9).padding(.bottom, 1)
            }
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.freshTitle)
                        .font(.display(size: 17, weight: .semibold))
                        .foregroundStyle(palette.ink)
                    Text(quest?.line(army) ?? Self.freshLine)
                        .font(.system(size: 13))
                        .foregroundStyle(palette.ink2)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let quest {
                    questButton(quest)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.ink2)
                }
            }
        }
        .padding(.top, 2)
        .padding(.bottom, 4)
    }

    // MARK: The champion

    /// The champion, standing on a small stone base.
    private func figure(_ slot: ArmySlot) -> some View {
        let rank: ArmyRank = army.record(for: slot).rank
        let piece = Piece(slot.kind, color: color, square: slot.square(for: color))
        // The same warm stone, lifted on a light card, where the dark one read as a puddle.
        let stone = LinearGradient(colors: palette.dark ? [Color(hex: 0x6A5D51), Color(hex: 0x2E2621)]
                                                        : [Color(hex: 0xD9CFC0), Color(hex: 0xA99C8B)],
                                   startPoint: .top, endPoint: .bottom)
        let base = Ellipse()
            .fill(stone)
            .frame(width: 40, height: 8)
            .shadow(color: palette.shadow, radius: 3, y: 2)
        let figure = PieceImage(piece: piece, theme: pieceTheme, size: 44, heirloom: army.heirloom(for: slot))
            .modifier(VeteranAura(rank: rank, piece: piece, theme: pieceTheme, size: 44, onBoard: false))
            .frame(width: 44, height: 44)
            .padding(.bottom, 3)
        return ZStack(alignment: .bottom) {
            base
            figure
        }
        .frame(width: 46, height: 50)
    }

    /// Its name carved in Cinzel (gold for a Legend) and, under it, its rank and the XP to
    /// the next rank.
    private func words(_ slot: ArmySlot) -> some View {
        let record: PieceRecord = army.record(for: slot)
        let named: Bool = record.name != nil
        let nameColor: Color = record.rank == .legend ? palette.goldInk : palette.ink
        var parts: [String] = [record.rank.title]
        if let next = record.rank.next {
            parts.append("\(next.threshold - record.xp) XP to \(next.title)")
        } else {
            parts.append("\(record.xp) XP")
        }
        return VStack(alignment: .leading, spacing: 3) {
            Text(record.name ?? slot.title)
                .font(.custom(Self.nameFont, fixedSize: named ? 19 : 16))
                .foregroundStyle(nameColor)
                // Never cut (Alex, 2026-12-10): a long name the player gave takes a second line.
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
            // One line where it fits. In Rooms' narrower card (a long quest button, "Play the
            // Berserker", leaves little room) the rank and the XP take a line each, so the dot
            // between them is never left hanging at a line's end.
            ViewThatFits(in: .horizontal) {
                rankLine(parts.joined(separator: " · "))
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(parts, id: \.self) { rankLine($0) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rankLine(_ words: String) -> some View {
        Text(words.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(palette.ink2)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    // MARK: The quest

    /// The gold button that plays the quest's rival. The quest's words live in the Army screen
    /// and in VoiceOver.
    private func questButton(_ quest: ArmyQuest) -> some View {
        let words: String = quest.button(army)
        let rival: MatchController.Level = quest.rival
        return Button {
            play(rival)
        } label: {
            HStack(spacing: 6) {
                Text(words)
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Image(systemName: "arrow.right")
                    .font(.system(size: 11, weight: .bold))
            }
            .foregroundStyle(Color(hex: 0x2A1E0F))
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(HomeAuroraPalette.goldButton))
            .contentShape(Capsule().inset(by: -6))
        }
        .buttonStyle(HomeStagePress())
        .layoutPriority(1)
    }

    // MARK: VoiceOver

    private func spoken(champion: ArmySlot?, quest: ArmyQuest?) -> String {
        var parts: [String] = []
        if let champion {
            let record = army.record(for: champion)
            parts.append("Champion \(army.displayName(of: champion)), \(record.rank.title)")
            parts.append(contentsOf: army.deeds(of: champion))
        } else if quest == nil {
            parts.append(Self.freshTitle)
            parts.append(Self.freshLine)
        }
        if let quest { parts.append(quest.line(army)) }
        return parts.joined(separator: ". ")
    }
}

/// Training and Your army on Home as one slim gold ribbon right under Next game, split in two
/// by a fine gold line (Alex, 2026-12-13: "Training should be on the homepage somewhere, as well
/// as your army"; picked C, the gold ribbon up top). Left: Training, its jade laurel jewel and
/// today's session. Right: Your army, the champion small on its stone base with its name in
/// Cinzel, and a fine gold "?" that plays the army's film. While the Meet your army card still
/// shows, the army half waits and Training takes the whole ribbon, so the army never shows twice.
struct HomeAuroraRibbon: View {
    /// What the army half needs, handed down from Home.
    struct Army {
        let army: ArmyStore
        let color: Piece.Color
        let pieceTheme: BoardTheme
    }

    /// Today's session with the coach, in a few words ("8 min with Leo").
    let training: String
    let army: Army?
    let palette: HomeAuroraPalette
    let train: () -> Void
    var openArmy: () -> Void = {}
    /// Plays the army's film (Alex, 2026-12-13: "a way where you can select the question mark
    /// ... so you can see the video as to what it is").
    var help: (() -> Void)? = nil

    static let height: CGFloat = 66

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        HStack(spacing: 0) {
            trainingHalf
            if let army {
                Rectangle()
                    .fill(LinearGradient(colors: [palette.gold.opacity(0), palette.gold.opacity(0.6), palette.gold.opacity(0)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 1, height: 40)
                    .accessibilityHidden(true)
                armyHalf(army)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.height)
        .auroraCard(shape, palette: palette, glow: palette.gold)
        .overlay {
            shape.strokeBorder(palette.gold.opacity(0.35), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
    }

    // MARK: Training

    private var trainingHalf: some View {
        Button(action: train) {
            HStack(spacing: 10) {
                HomeAuroraJewel(glyph: Glyphs.fineLaurel, stone: .jade)
                    .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    eyebrow("Training", ink: palette.teal)
                    Text(training)
                        .font(.system(size: 15, weight: .regular, design: .serif))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                // Alone on the ribbon its right half stood empty; a small arrow says it opens.
                if army == nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.goldInk)
                        .padding(.trailing, 10)
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeStagePress())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens today's training")
        .accessibilityIdentifier("homeTraining")
    }

    // MARK: Your army

    private func armyHalf(_ model: Army) -> some View {
        let champion: ArmySlot? = model.army.champion
        return HStack(spacing: 0) {
            Button(action: openArmy) {
                HStack(spacing: 8) {
                    figure(model, champion: champion)
                    VStack(alignment: .leading, spacing: 2) {
                        eyebrow("Your army", ink: palette.goldInk)
                        Text(name(model, champion: champion))
                            .font(.custom(HomeAuroraArmy.nameFont, fixedSize: 14))
                            .foregroundStyle(nameColor(model, champion: champion))
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 10)
                .frame(maxWidth: .infinity, minHeight: Self.height)
                .contentShape(Rectangle())
            }
            .buttonStyle(HomeStagePress())
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens your army")
            .accessibilityIdentifier("homeArmy")
            if let help { helpButton(help) }
        }
        .frame(maxWidth: .infinity)
    }

    /// The champion small on its stone base; before any game, the king's knight stands in.
    private func figure(_ model: Army, champion: ArmySlot?) -> some View {
        let slot: ArmySlot = champion ?? .kingsKnight
        let rank: ArmyRank = model.army.record(for: slot).rank
        let piece = Piece(slot.kind, color: model.color, square: slot.square(for: model.color))
        let stone = LinearGradient(colors: palette.dark ? [Color(hex: 0x6A5D51), Color(hex: 0x2E2621)]
                                                        : [Color(hex: 0xD9CFC0), Color(hex: 0xA99C8B)],
                                   startPoint: .top, endPoint: .bottom)
        return ZStack(alignment: .bottom) {
            Ellipse()
                .fill(stone)
                .frame(width: 32, height: 7)
                .shadow(color: palette.shadow, radius: 2, y: 1.5)
            PieceImage(piece: piece, theme: model.pieceTheme, size: 36, heirloom: model.army.heirloom(for: slot))
                .modifier(VeteranAura(rank: rank, piece: piece, theme: model.pieceTheme, size: 36, onBoard: false))
                .frame(width: 36, height: 36)
                .padding(.bottom, 3)
        }
        .frame(width: 38, height: 42)
        .accessibilityHidden(true)
    }

    /// A fine gold "?" ring at the ribbon's end that plays the army's film.
    private func helpButton(_ help: @escaping () -> Void) -> some View {
        Button(action: help) {
            Image(systemName: "questionmark")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(palette.goldInk)
                .frame(width: 22, height: 22)
                .background(Circle().strokeBorder(palette.gold.opacity(0.6), lineWidth: 1))
                .frame(width: 40, height: Self.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(HomeStagePress())
        .accessibilityLabel("How the army works")
        .accessibilityHint("Plays the army's film")
        .accessibilityIdentifier("homeArmyHelp")
    }

    private func eyebrow(_ words: String, ink: Color) -> some View {
        Text(words.uppercased())
            .font(.system(size: 9.5, weight: .bold))
            .tracking(1.2)
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private func name(_ model: Army, champion: ArmySlot?) -> String {
        guard let champion else { return "Sixteen pieces" }
        return model.army.record(for: champion).name ?? champion.title
    }

    private func nameColor(_ model: Army, champion: ArmySlot?) -> Color {
        guard let champion, model.army.record(for: champion).rank == .legend else { return palette.ink }
        return palette.goldInk
    }
}
