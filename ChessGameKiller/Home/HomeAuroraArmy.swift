import ChessKit
import SwiftUI

/// Your army in Rooms (moved off the Aurora home, Alex 2026-11-24), as one slim strip (Alex's picks, 2026-11-12: "A and
/// C together", then "move the Army to the bottom ... more of a rectangle", then B, the slim
/// strip). The champion, your most experienced piece, stands small on its stone base beside its
/// name carved in Cinzel (gold once it is a Legend) and its rank; at the end, the gold button for
/// the army's job today (free a held piece, or help one to its next rank). Nothing glows (Alex,
/// 2026-11-11). A tap anywhere else opens the army, where the quest's words, the bars and all
/// sixteen pieces are.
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
        return HStack(alignment: .center, spacing: 12) {
            if let champion {
                figure(champion)
                words(champion)
            } else {
                Text("Sixteen pieces, each remembers its games. Play a rival and they start earning names.")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            }
            if let quest {
                questButton(quest)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .clipShape(shape)
        .auroraCard(shape, palette: palette)
        .contentShape(shape)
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
        let rankWords: String = parts.joined(separator: " · ").uppercased()
        return VStack(alignment: .leading, spacing: 3) {
            Text(record.name ?? slot.title)
                .font(.custom(Self.nameFont, size: named ? 19 : 16))
                .foregroundStyle(nameColor)
                // Never cut (Alex, 2026-12-10): a long name the player gave takes a second line.
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
            Text(rankWords)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(palette.ink2)
                // Two lines in Rooms' narrower card before it would cut off (a long quest
                // button, "Play the Berserker", leaves little room).
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        }
        if let quest { parts.append(quest.line(army)) }
        return parts.joined(separator: ". ")
    }
}

/// Your army as a tile on Home, beside Training under Today's Move (Alex picked "Twin tiles",
/// 2026-12-13). The champion stands on its stone base where Training has its jewel, its name
/// carved in Cinzel under a gold "Your army" eyebrow, then its rank and the games together. A tap
/// opens the army, where its quest, bars and all sixteen pieces are.
struct HomeAuroraArmyTile: View {
    /// What the tile needs from the army, handed down from Home.
    struct Model {
        let army: ArmyStore
        let color: Piece.Color
        let pieceTheme: BoardTheme
    }

    let model: Model
    let palette: HomeAuroraPalette
    let action: () -> Void
    /// Plays the army's film (Alex, 2026-12-13: "a way where you can select the question mark
    /// ... so you can see the video as to what it is").
    var help: (() -> Void)? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let champion: ArmySlot? = model.army.champion
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                figure(champion)
                    .frame(width: 56, height: 56, alignment: .bottomLeading)
                    .padding(.bottom, 14)
                Spacer(minLength: 0)
                Text("YOUR ARMY")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(palette.goldInk)
                    .lineLimit(1)
                Text(name(champion))
                    .font(.custom(HomeAuroraArmy.nameFont, size: 16))
                    .foregroundStyle(nameColor(champion))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 5)
                Text(detail(champion))
                    .font(.system(size: 12))
                    .foregroundStyle(palette.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 3)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .auroraCard(shape, palette: palette, glow: palette.gold)
            .contentShape(shape)
        }
        .buttonStyle(HomeStagePress())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("homeArmyTile")
        .accessibilityHint("Opens your army")
        // The "?" sits beside the tile's button, not inside it: a button in a button's label
        // doesn't take its taps reliably.
        .overlay(alignment: .topTrailing) {
            if let help { helpButton(help) }
        }
    }

    /// A fine gold "?" ring in the corner that plays the army's film.
    private func helpButton(_ help: @escaping () -> Void) -> some View {
        Button(action: help) {
            Image(systemName: "questionmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(palette.goldInk)
                .frame(width: 24, height: 24)
                .background(Circle().strokeBorder(palette.gold.opacity(0.6), lineWidth: 1))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(HomeStagePress())
        .padding(4)
        .accessibilityLabel("How the army works")
        .accessibilityHint("Plays the army's film")
        .accessibilityIdentifier("homeArmyHelp")
    }

    /// The champion on its small stone base; before any game, the king's knight stands in.
    private func figure(_ champion: ArmySlot?) -> some View {
        let slot: ArmySlot = champion ?? .kingsKnight
        let army: ArmyStore = model.army
        let rank: ArmyRank = army.record(for: slot).rank
        let piece = Piece(slot.kind, color: model.color, square: slot.square(for: model.color))
        let stone = LinearGradient(colors: palette.dark ? [Color(hex: 0x6A5D51), Color(hex: 0x2E2621)]
                                                        : [Color(hex: 0xD9CFC0), Color(hex: 0xA99C8B)],
                                   startPoint: .top, endPoint: .bottom)
        return ZStack(alignment: .bottom) {
            Ellipse()
                .fill(stone)
                .frame(width: 46, height: 9)
                .shadow(color: palette.shadow, radius: 3, y: 2)
            PieceImage(piece: piece, theme: model.pieceTheme, size: 50, heirloom: army.heirloom(for: slot))
                .modifier(VeteranAura(rank: rank, piece: piece, theme: model.pieceTheme, size: 50, onBoard: false))
                .frame(width: 50, height: 50)
                .padding(.bottom, 4)
        }
        .frame(width: 56, height: 56)
        .accessibilityHidden(true)
    }

    private func name(_ champion: ArmySlot?) -> String {
        guard let champion else { return "Sixteen pieces" }
        return model.army.record(for: champion).name ?? champion.title
    }

    private func nameColor(_ champion: ArmySlot?) -> Color {
        guard let champion, model.army.record(for: champion).rank == .legend else { return palette.ink }
        return palette.goldInk
    }

    private func detail(_ champion: ArmySlot?) -> String {
        guard let champion else { return "Each remembers its games" }
        let rank: String = model.army.record(for: champion).rank.title
        guard let together = HomeAuroraArmy.note(model.army) else { return rank }
        return "\(rank) · \(together.replacingOccurrences(of: " together", with: ""))"
    }
}
