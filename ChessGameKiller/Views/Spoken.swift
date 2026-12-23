import SwiftUI
import UIKit

/// What VoiceOver is told, in an order that loses nothing. A move on the board is said at once
/// and to its end. A grade, a rival's remark or a result waits until that has been said.
@MainActor
enum Spoken {
    /// Tests listen here: the words, and whether they are said at once.
    static var heard: ((_ words: String, _ atOnce: Bool) -> Void)?

    static func now(_ words: String) {
        guard !words.isEmpty else { return }
        heard?(words, true)
        guard UIAccessibility.isVoiceOverRunning else { return }
        var line = AttributedString(words)
        line.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(line).post()
    }

    static func next(_ words: String) {
        guard !words.isEmpty else { return }
        heard?(words, false)
        guard UIAccessibility.isVoiceOverRunning else { return }
        var line = AttributedString(words)
        line.accessibilitySpeechAnnouncementPriority = .low
        AccessibilityNotification.Announcement(line).post()
    }

    /// The wait before the next move plays by itself. With VoiceOver on, long enough for `words` to be said.
    static func pace(_ usual: Duration, after words: String = "White: Knight takes the pawn on e5") -> Duration {
        UIAccessibility.isVoiceOverRunning ? max(usual, CoachVoice.readingTime(words)) : usual
    }
}
