import SwiftUI

/// How a rival's words look under its name on the game screen. Its taunt and its remarks wrap
/// to two lines, so the whole line is read and never cut off.
///
/// Alex, 2026-12-10: the dripping letters were very hard to read; picked B "Cold Bone".
/// - The Ashen King, the last of them, speaks in crisp royal capitals (Cinzel, Home's carved
///   face) in cold bone white, with a thin blood red line down the left.
/// - The rivals below him speak in the same capitals in tarnished silver, with no line, so
///   they read just as easily and the King still stands apart.
///
/// Cinzel is SIL OFL, bundled with the app (Design.swift).
struct RivalLetters: ViewModifier {
    enum Voice {
        /// The Ashen King.
        case bone
        /// Every other rival.
        case silver

        init(_ level: MatchController.Level) {
            self = level == .grandmaster ? .bone : .silver
        }
    }

    let voice: Voice
    let theme: BoardTheme

    /// Cinzel runs wide, so a little smaller than the old faces keeps a line in two rows.
    static let size: CGFloat = 16.5

    /// Bone white on the dark looks, near-black on the light ones; tarnished silver or slate for
    /// the other rivals.
    static func ink(_ voice: Voice, dark: Bool) -> Color {
        switch voice {
        case .bone: return dark ? Color(red: 0.95, green: 0.92, blue: 0.85) : Color(red: 0.15, green: 0.12, blue: 0.11)
        case .silver: return dark ? Color(red: 0.76, green: 0.77, blue: 0.80) : Color(red: 0.27, green: 0.27, blue: 0.29)
        }
    }

    /// The King's thin blood line.
    static func blood(dark: Bool) -> Color {
        dark ? Color(red: 0.80, green: 0.08, blue: 0.11) : Color(red: 0.64, green: 0.03, blue: 0.06)
    }

    func body(content: Content) -> some View {
        content
            .font(.custom("Cinzel-Bold", size: Self.size, relativeTo: .footnote))
            .tracking(0.5)
            .lineSpacing(2)
            .foregroundStyle(Self.ink(voice, dark: theme.isDark))
            .shadow(color: .black.opacity(theme.isDark ? 0.85 : 0), radius: 3, y: 1)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, voice == .bone ? 10 : 0)
            .overlay(alignment: .leading) {
                if voice == .bone {
                    Capsule()
                        .fill(Self.blood(dark: theme.isDark))
                        .frame(width: 3)
                        .padding(.vertical, 2)
                }
            }
            .contentTransition(.opacity)
    }
}

extension View {
    /// The rival's taunt and remarks: cold bone with a blood line for the Ashen King, tarnished
    /// silver for the rest.
    func rivalLetters(_ voice: RivalLetters.Voice, theme: BoardTheme) -> some View {
        modifier(RivalLetters(voice: voice, theme: theme))
    }
}
