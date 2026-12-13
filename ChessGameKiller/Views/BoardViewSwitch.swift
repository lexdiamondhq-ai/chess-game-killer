import SwiftUI

/// Under the board, beside the moves: Tilted or Flat, one tap. Tilted plays the carved 3D pieces
/// standing on a tilted board; Flat looks straight down on the flat pieces. Either one turns the
/// 3D board on, and a board without a 3D version moves to one that has it.
struct BoardViewSwitch: View {
    /// The board in play: the player's look, or a rival's board.
    let theme: BoardTheme
    /// Drawn for a dark desk (the Writing Desk in a game against a person, Alex's pick L2):
    /// a dark capsule with a fine gold edge, the chosen side filled with gold.
    var gilded = false
    /// Short words, "3D | Flat", with a hairline between and no icons (Playing a Friend, matched to
    /// Alex's Elegance Pass mockup, 2026-12-05). "3D" and "Flat" are also the spoken names (Alex, 2026-12-09: "tilted" means playing badly).
    var short = false
    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted
    @AppStorage("boardTheme") private var themeID: BoardTheme.ID = .gilded
    @AppStorage("matchRival") private var matchRival = false
    @Namespace private var marker

    private var accent: Color { theme.accent ?? .accentColor }

    private var current: BoardTilt? {
        Self.showing(theme, threeD: sculpted3D, framing: tilt.framing)
    }

    var body: some View {
        // On a look with no 3D board (Classic, Neon, a rival's board) neither side is on, and a tap
        // quietly swapped the player's look for Gilded, so the switch stays away there, as it
        // always has in Analyze (Alex's pick 6A, screen review 2026-11-19). Settings changes looks.
        if current != nil {
            HStack(spacing: 0) {
                segment(.tilted, symbol: "perspective")
                if short {
                    Text("|")
                        .font(.app(.footnote, weight: .regular))
                        .foregroundStyle(Color.secondary.opacity(0.6))
                        .padding(.horizontal, 1)
                        .accessibilityHidden(true)
                }
                segment(.flat, symbol: "square.grid.2x2")
            }
            .padding(3)
            .frame(maxHeight: 32)
            .background {
                if gilded {
                    Capsule().fill(Color.black.opacity(0.28))
                        .overlay { Capsule().strokeBorder(Polish.goldBase(dark: true).opacity(0.5), lineWidth: 0.8) }
                }
            }
            .modifier(SwitchGlass(on: !gilded))
            .fixedSize(horizontal: true, vertical: false)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Board view")
        }
    }

    private func segment(_ choice: BoardTilt, symbol: String) -> some View {
        let isOn = current == choice
        return Button {
            pick(choice)
        } label: {
            HStack(spacing: 4) {
                if short {
                    Text(choice == .tilted ? "3D" : "Flat")
                } else {
                    Image(systemName: symbol)
                        .imageScale(.small)
                    Text(choice.title)
                }
            }
            .font(.app(.footnote, weight: .semibold))
            .foregroundStyle(segmentInk(isOn))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(maxHeight: .infinity)
            .background {
                if isOn && gilded {
                    Capsule()
                        .fill(LinearGradient(colors: [Polish.buttonMetal(nil).top, Polish.buttonMetal(nil).foot],
                                             startPoint: .top, endPoint: .bottom))
                        .matchedGeometryEffect(id: "on", in: marker)
                } else if isOn {
                    Capsule()
                        .fill(accent.opacity(0.22))
                        .overlay { Capsule().strokeBorder(accent.opacity(0.5), lineWidth: 0.75) }
                        .matchedGeometryEffect(id: "on", in: marker)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func segmentInk(_ isOn: Bool) -> Color {
        if gilded { return isOn ? Color(hex: 0x2A1C08) : Color(hex: 0xD9C7A4) }
        return isOn ? Color.primary : Color.secondary
    }

    private func pick(_ choice: BoardTilt) {
        let change = Self.change(inPlay: theme, chosen: .named(themeID))
        withAnimation(.snappy) {
            if change.leavesRivalBoard { matchRival = false }
            if let look = change.look { themeID = look }
            sculpted3D = true
            tilt = choice
        }
    }

    /// The view on show, or nil while the board is drawn flat in 2D (a look without a 3D board).
    static func showing(_ theme: BoardTheme, threeD: Bool, framing: SculptedCamera.Framing) -> BoardTilt? {
        guard BoardView.playsIn3D(theme, setting: threeD) else { return nil }
        return framing == .seated ? .flat : .tilted
    }

    /// What else a pick changes, so a 3D board is in play afterwards.
    struct Change: Equatable {
        /// Match rival goes off: the rival's board, which has no 3D version, gives way to the player's look.
        var leavesRivalBoard = false
        /// The player's look has no 3D version either: the game moves to Gilded.
        var look: BoardTheme.ID?
    }

    static func change(inPlay theme: BoardTheme, chosen: BoardTheme) -> Change {
        guard theme.sculptedLook == nil else { return Change() }
        var change = Change()
        // A board in play other than the player's own is the rival's, there through Match rival.
        change.leavesRivalBoard = theme.id != chosen.id
        if chosen.sculptedLook == nil { change.look = .gilded }
        return change
    }
}

/// The switch's usual glass, left off on the gilded desk version.
private struct SwitchGlass: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        if on {
            content.glassPane(Capsule())
        } else {
            content
        }
    }
}

/// The "3D pieces" switch left Settings (Alex, 2026-11-09: retire the old flat board), so a
/// switch turned off before goes back to its default, on, at launch: every look with a 3D board
/// plays on it, Tilted or Flat. The setting itself stays for the screenshot runs and the tests,
/// which still draw a look flat.
enum SculptedSetting {
    static let key = "sculpted3D"

    static func settle(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}
