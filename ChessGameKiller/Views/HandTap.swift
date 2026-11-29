import UIKit

/// One tap in the hand, played by the phone's Taptic Engine.
///
/// The board's taps are named here and played directly, not through SwiftUI's `SensoryFeedback`.
/// SwiftUI's three weights cannot be told apart everywhere: on the iOS 18 simulator the tests
/// run on, its medium and its heavy compare equal to its light (a test caught it on
/// 2026-11-29), so a quiet move, a capture and a checkmate would all feel the same there.
/// Played this way each is its own tap on every iPhone.
enum HandTap: Equatable {
    /// One knock. The style is what landed: light, medium or heavy, `.rigid` for something
    /// sharp, `.soft` for something dull. `strength` is how hard it lands, from 0 to 1.
    case knock(UIImpactFeedbackGenerator.FeedbackStyle, strength: CGFloat = 1)
    /// The bright rise of a win.
    case success
    /// The two-beat stumble of bad news.
    case warning

    static let light = HandTap.knock(.light)
    static let medium = HandTap.knock(.medium)
    static let heavy = HandTap.knock(.heavy)
}

@MainActor
extension HandTap {
    /// One engine for each style of knock, made the first time it is needed and kept.
    private static var knockers: [Int: UIImpactFeedbackGenerator] = [:]
    private static let herald = UINotificationFeedbackGenerator()

    private static func knocker(_ style: UIImpactFeedbackGenerator.FeedbackStyle) -> UIImpactFeedbackGenerator {
        if let made = knockers[style.rawValue] { return made }
        let made = UIImpactFeedbackGenerator(style: style)
        knockers[style.rawValue] = made
        return made
    }

    /// Wakes the engine for taps that are about to be played, so the first of them lands on
    /// time with its piece and its sound.
    static func ready(_ taps: [HandTap]) {
        for tap in taps {
            switch tap {
            case .knock(let style, _): knocker(style).prepare()
            case .success, .warning: herald.prepare()
            }
        }
    }

    /// Plays the tap now. Nothing is felt on a device without the engine, or with the phone's
    /// own haptics switched off.
    func play() {
        switch self {
        case .knock(let style, let strength): Self.knocker(style).impactOccurred(intensity: strength)
        case .success: Self.herald.notificationOccurred(.success)
        case .warning: Self.herald.notificationOccurred(.warning)
        }
    }
}
