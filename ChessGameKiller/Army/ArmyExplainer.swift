import SwiftUI

/// What the army is, as a 27-second film that Leo tells (Alex, 2026-12-09: "it's difficult to
/// understand what they even are"; the film replaced three still cards the same night). The Wolf
/// Knight in his war tent with his sixteen ivory pieces: they are his army and remember every
/// game; one knight is honored as Piece of the Match; it earns a name, a scar sealed in gold, a
/// gold name; and every piece glows. Leo's words run under it in ivory italic serif (Alex,
/// 2026-12-10: "elegant text"). It is an introduction, never a surprise after a match (Alex,
/// 2026-12-10): a "Meet your army" card on Home until it has been watched once, the first open
/// of the army page if the card was passed by, and any time from the "?" beside Your army in the
/// You panel or the army page's menu (How the army works).
enum ArmyExplainer {
    static let key = "armyExplainerSeen"

    static var url: URL? { Bundle.main.url(forResource: "army-film", withExtension: "mp4") }

    /// Once, the first time the army comes up. Never in tests or CI's pictures, and not without the file.
    static func shouldShow(_ defaults: UserDefaults = .standard, underTest: Bool = Welcome.isUnderTest) -> Bool {
        guard !underTest, defaults.string(forKey: "showcase") == nil,
              defaults.string(forKey: "showcaseOpen") == nil else { return false }
        return !defaults.bool(forKey: key) && url != nil
    }

    /// Home's "Meet your army" card, until the film has been watched once. Not in the App Store
    /// pictures (showcase), and not without the file.
    static func showsHomeCard(seen: Bool, _ defaults: UserDefaults = .standard) -> Bool {
        guard !seen, url != nil else { return false }
        return defaults.string(forKey: "showcase") == nil && defaults.string(forKey: "showcaseOpen") == nil
    }

    static func markSeen(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key)
    }
}

/// The army's film, full screen with Skip, as Learn's and Chess DNA's play. The app's own music
/// (Home's strings, a rival's theme) rests while Leo talks and comes back after.
struct ArmyFilmView: View {
    let done: () -> Void

    var body: some View {
        LearnFilmView(url: ArmyExplainer.url) {
            ArmyExplainer.markSeen()
            done()
        }
        .onAppear { SoundBoss.shared.voice(true) }
        .onDisappear {
            SoundBoss.shared.voice(false)
            CoachVoice.pickUpMusic()
        }
    }
}
