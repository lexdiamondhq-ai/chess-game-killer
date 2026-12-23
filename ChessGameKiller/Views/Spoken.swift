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
}
