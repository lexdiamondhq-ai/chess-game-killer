import SwiftUI

/// The one-time notice before something of the player's goes to an AI company: a board photo
/// (the scan), what they tell the coach (Talk it through), or a whole game (the coach's review).
/// It says in plain words what is sent, to whom and why, and waits for Agree. The yes is
/// remembered per feature on this phone; "Not now" leaves the feature unused, and the notice
/// comes back the next time. (App Store guideline 5.1.2(i): third-party AI needs the player's
/// permission first.)
enum AINotice: String, CaseIterable, Identifiable, Sendable {
    /// A photo of a board, read by Claude (scanner/).
    case scan
    /// The player's plan in words and the position, answered by Claude and voiced by ElevenLabs (coach/).
    case talk
    /// A finished game, reviewed by Claude and voiced by ElevenLabs (coach/).
    case review

    var id: String { rawValue }

    /// Where the yes is remembered.
    var key: String { "aiNotice.agreed.\(rawValue)" }

    var title: String {
        switch self {
        case .scan: return "Before your first scan"
        case .talk: return "Before you talk it through"
        case .review: return "Before your first review"
        }
    }

    /// What is sent, to whom, and that it isn't kept for training. `coach` is the coach's name.
    func message(coach: String) -> String {
        switch self {
        case .scan:
            return "Your board picture is sent to our server and on to Anthropic, an AI company, to read the pieces from it. "
                + "Where it was taken is removed first. The picture is not stored, and it is not used to train AI."
        case .talk:
            return "What you say or type, and the position on the board, are sent to our server and on to Anthropic, an AI company, to write \(coach)'s answer. "
                + "It is not used to train AI. \(coach)'s answer (not your words) goes to ElevenLabs to be spoken aloud."
        case .review:
            return "This game's moves and ratings are sent to our server and on to Anthropic, an AI company, to write the review. "
                + "No person's name is sent, and nothing is used to train AI. The review's words go to ElevenLabs to be spoken in \(coach)'s voice."
        }
    }

    func isAgreed(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key)
    }

    func agree(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key)
    }

    /// Takes every yes back: each notice is shown again before its feature next runs.
    static func askAgain(_ defaults: UserDefaults = .standard) {
        for notice in allCases { defaults.removeObject(forKey: notice.key) }
    }
}

extension View {
    /// Shows a waiting AI notice. Agree remembers the yes and runs `agreed`; Not now runs `declined`.
    func aiNotice(_ notice: Binding<AINotice?>,
                  agreed: @escaping (AINotice) -> Void,
                  declined: @escaping (AINotice) -> Void = { _ in }) -> some View {
        alert(notice.wrappedValue?.title ?? "",
              isPresented: Binding(get: { notice.wrappedValue != nil },
                                   set: { shown in if !shown { notice.wrappedValue = nil } }),
              presenting: notice.wrappedValue) { item in
            Button("Agree") {
                item.agree()
                agreed(item)
            }
            Button("Not now", role: .cancel) {
                declined(item)
            }
        } message: { item in
            Text(item.message(coach: Coach.current.name) + "\n\nThe privacy policy in Settings has the details.")
        }
    }
}
