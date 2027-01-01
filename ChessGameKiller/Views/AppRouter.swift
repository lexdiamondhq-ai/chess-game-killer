import Observation
import SwiftUI

/// Single presentation coordinator for the app's root full-screen covers and sheets.
///
/// Replaces stacked sibling `.fullScreenCover` / `.sheet` modifiers and sleep-based
/// handoffs with one active cover, one active sheet, and an `onDismiss`-driven queue so
/// UIKit never drops a presentation while a previous screen is still dismissing.
@MainActor
@Observable
final class AppRouter {
    /// Full-screen destinations presented over Home or the game board.
    enum Cover: Identifiable {
        case training(door: TrainDoor?)
        case daily
        case puzzles
        case games(opening: UUID?, ply: Int?)
        case army
        case welcomeFilm(choice: WelcomeChoice)
        case nextRivalFilm(level: MatchController.Level, setup: MatchController.Setup)
        /// The scene after a rival falls for the first time: the road to the next one
        /// (`VictorySceneView`). The Trophy Hall plays them again on its own.
        case victory(beaten: MatchController.Level)
        case lesson(Lesson)
        case session(SessionPlan)
        case talk(TalkSession)

        var id: String {
            switch self {
            case .training(let door): return "training.\(door?.rawValue ?? "hub")"
            case .daily: return "daily"
            case .puzzles: return "puzzles"
            case .games(let opening, let ply): return "games.\(opening?.uuidString ?? "all").\(ply.map(String.init) ?? "none")"
            case .army: return "army"
            case .welcomeFilm(let choice): return "welcomeFilm.\(choice.experience.level.rawValue)"
            case .nextRivalFilm(let level, _): return "nextRivalFilm.\(level.rawValue)"
            case .victory(let beaten): return "victory.\(beaten.rawValue)"
            case .lesson(let lesson): return "lesson.\(lesson.id)"
            case .session(let plan): return "session.\(plan.id.uuidString)"
            case .talk(let session): return "talk.\(ObjectIdentifier(session).hashValue)"
            }
        }

        var isWelcomeFilm: Bool {
            if case .welcomeFilm = self { return true }
            return false
        }

        var isTalk: Bool {
            if case .talk = self { return true }
            return false
        }

        /// Whether Home's ambient music and rival themes should rest while this cover is up.
        var coversMusic: Bool {
            switch self {
            case .training, .daily, .puzzles, .games, .army, .lesson, .session, .talk,
                 .welcomeFilm, .nextRivalFilm, .victory:
                return true
            }
        }
    }

    /// Modal sheets presented over Home or the game board.
    enum Sheet: Identifiable, Equatable {
        case newGame
        case settings
        case premium
        case analyze

        var id: String {
            switch self {
            case .newGame: return "newGame"
            case .settings: return "settings"
            case .premium: return "premium"
            case .analyze: return "analyze"
            }
        }
    }

    var cover: Cover?
    var sheet: Sheet?

    /// True while the launch opening film (`GildedKnightOpening`) covers the first frames.
    var launchFilmActive = false
    /// True while first-run onboarding (`WelcomeFlow` or `IntroFilmView`) is active.
    var onboardingActive = false

    /// External deep links, push notifications, and invite banners wait until onboarding finishes.
    var isBlockingExternalLinks: Bool {
        launchFilmActive || onboardingActive || cover?.isWelcomeFilm == true
    }

    /// True whenever the router has any modal presented.
    var isPresenting: Bool {
        cover != nil || sheet != nil
    }

    /// Pending transition waiting for the current cover or sheet to finish dismissing.
    private var queuedCover: Cover?
    private var queuedSheet: Sheet?
    private var afterDismiss: (() -> Void)?
    private var settleTask: Task<Void, Never>?

    /// Presents a full-screen cover cleanly, dismissing any active cover/sheet first and
    /// waiting for dismissal to finish before presenting the new screen.
    func present(_ next: Cover) {
        queuedSheet = nil
        afterDismiss = nil
        settleTask?.cancel()
        settleTask = nil

        if cover != nil || sheet != nil {
            queuedCover = next
            cover = nil
            sheet = nil
            ScreenCovers.close()
            return
        }
        if ScreenCovers.anyUp || ChallengePresenter.isTransitioning {
            queuedCover = next
            ScreenCovers.close()
            scheduleSettle()
            return
        }
        cover = next
    }

    /// Presents a sheet cleanly, dismissing any active cover/sheet first.
    func present(_ next: Sheet) {
        queuedCover = nil
        afterDismiss = nil
        settleTask?.cancel()
        settleTask = nil

        if cover != nil || sheet != nil {
            queuedSheet = next
            cover = nil
            sheet = nil
            ScreenCovers.close()
            return
        }
        if ScreenCovers.anyUp || ChallengePresenter.isTransitioning {
            queuedSheet = next
            ScreenCovers.close()
            scheduleSettle()
            return
        }
        sheet = next
    }

    /// Dismisses any presented cover, sheet, and child modal. Runs `action` once dismissal completes.
    func dismissAll(then action: (() -> Void)? = nil) {
        queuedCover = nil
        queuedSheet = nil
        settleTask?.cancel()
        settleTask = nil

        if cover != nil || sheet != nil {
            afterDismiss = action
            cover = nil
            sheet = nil
            ScreenCovers.close()
            return
        }
        if ScreenCovers.anyUp || ChallengePresenter.isTransitioning {
            afterDismiss = action
            ScreenCovers.close()
            scheduleSettle()
            return
        }
        action?()
    }

    /// Dismisses only the active cover (optionally without animation) and runs `action` on dismiss.
    func dismissCover(animated: Bool = true, then action: (() -> Void)? = nil) {
        guard cover != nil else {
            action?()
            return
        }
        if let action { afterDismiss = action }
        if animated {
            cover = nil
        } else {
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { cover = nil }
        }
    }

    /// Called from the root `.fullScreenCover(item: $router.cover, onDismiss:)` callback.
    func coverDidDismiss() {
        guard cover == nil, sheet == nil else { return }
        flushQueue()
    }

    /// Called from the root `.sheet(item: $router.sheet, onDismiss:)` callback.
    func sheetDidDismiss() {
        guard cover == nil, sheet == nil else { return }
        flushQueue()
    }

    private func flushQueue() {
        guard queuedCover != nil || queuedSheet != nil || afterDismiss != nil else { return }
        if ScreenCovers.anyUp || ChallengePresenter.isTransitioning {
            scheduleSettle()
            return
        }
        if let action = afterDismiss {
            afterDismiss = nil
            action()
        } else if let next = queuedCover {
            queuedCover = nil
            cover = next
        } else if let next = queuedSheet {
            queuedSheet = nil
            sheet = next
        }
    }

    private func scheduleSettle() {
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            // What waits here opens however long the screen over it stays up.
            repeat {
                await ScreenCovers.settled()
                guard !Task.isCancelled else { return }
            } while ScreenCovers.anyUp || ChallengePresenter.isTransitioning
            guard let self else { return }
            self.settleTask = nil
            guard self.cover == nil, self.sheet == nil else { return }
            if let action = self.afterDismiss {
                self.afterDismiss = nil
                action()
            } else if let next = self.queuedCover {
                self.queuedCover = nil
                self.cover = next
            } else if let next = self.queuedSheet {
                self.queuedSheet = nil
                self.sheet = next
            }
        }
    }
}
