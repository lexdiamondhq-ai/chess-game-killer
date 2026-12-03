import UIKit

/// Reference-counted screen-awake manager so rival games and friend/online games never
/// clobber each other's `UIApplication.shared.isIdleTimerDisabled` setting.
@MainActor
final class IdleTimerCoordinator {
    enum Reason: Hashable {
        case rivalClock
        case friendClock
    }

    static let shared = IdleTimerCoordinator()
    private var reasons: Set<Reason> = []

    func set(_ reason: Reason, active: Bool) {
        if active {
            reasons.insert(reason)
        } else {
            reasons.remove(reason)
        }
        UIApplication.shared.isIdleTimerDisabled = !reasons.isEmpty
    }
}
