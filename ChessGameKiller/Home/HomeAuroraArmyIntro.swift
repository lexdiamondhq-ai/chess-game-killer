import SwiftUI

/// "Meet your army" on Home (Alex, 2026-12-10: the army's film belongs in an introduction, not
/// after a match). A still from the film beside one line and a gold Watch pill. It stays until
/// the film has been watched once, then goes; the "?" beside Your army in the You panel plays it
/// any time after that.
struct HomeAuroraArmyIntro: View {
    let palette: HomeAuroraPalette
    let watch: () -> Void

    static let words = "Your 16 pieces remember every game."
    static let length = "27 seconds"

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: watch) {
            HStack(spacing: 14) {
                Image("army-film-still")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 78, height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(palette.gold.opacity(0.55), lineWidth: 1)
                    }
                    .overlay {
                        Image(systemName: "play.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(.black.opacity(0.35), in: Circle())
                            .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1))
                    }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Meet your army")
                        .font(.custom(HomeAuroraArmy.nameFont, size: 18))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(Self.words)
                        .font(.system(size: 14, weight: .regular, design: .serif))
                        .italic()
                        .foregroundStyle(palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text("Watch")
                            .font(.system(size: 13, weight: .bold))
                        Text("· \(Self.length)")
                            .font(.system(size: 12, weight: .semibold))
                            .opacity(0.75)
                    }
                    .lineLimit(1)
                    .foregroundStyle(Color(hex: 0x2A1E0F))
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(HomeAuroraPalette.goldButton))
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .auroraCard(shape, palette: palette, glow: palette.gold)
            .contentShape(shape)
        }
        .buttonStyle(HomeStagePress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Meet your army"))
        .accessibilityValue(Text("\(Self.words) A film, \(Self.length)."))
        .accessibilityHint(Text("Plays the army's film"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("home.meetArmy")
    }
}
