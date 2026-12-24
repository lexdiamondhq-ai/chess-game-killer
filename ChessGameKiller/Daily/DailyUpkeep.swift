import Foundation
import UIKit
import UserNotifications
import WidgetKit

/// Keeps the widget and the reminders in step with the daily habit: after every change, when the
/// app opens and when it goes away. Reads the army and the games for what the reminders say.
@MainActor
enum DailyUpkeep {
    /// The widget's kind, as the extension names it (DailyMoveWidget.kind).
    static let widgetKind = "DailyMove"

    private static var scheduleTask: Task<Void, Never>?

    static func refresh(daily: DailyStore, army: ArmyStore, lastGame: Date?, now: Date = .now) {
        let hero = army.hero
        daily.snapshot(hero: hero?.name, heroRank: hero?.rank.title).write()
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        let plans = DailyReminders.plan(now: now, hour: daily.usualHour,
                                        facts: facts(daily: daily, army: army, lastGame: lastGame, now: now))
        let previous = scheduleTask
        scheduleTask = Task {
            await previous?.value
            await DailyReminders.schedule(plans)
        }
    }

    /// What the reminders can talk about, from the streak, the army and the last game.
    static func facts(daily: DailyStore, army: ArmyStore, lastGame: Date?, now: Date = .now,
                      calendar: Calendar = .current) -> ReminderFacts {
        var facts = ReminderFacts()
        facts.streak = daily.streakDays(on: now)
        facts.doneToday = daily.isDone(on: now)
        facts.puzzleHeadline = daily.puzzle(on: now)?.headline
        if let hero = army.hero {
            facts.hero = hero.name
            facts.heroKind = hero.slot.kind.word
            let record = army.record(for: hero.slot)
            // Close to the next rank: worth a nudge.
            if let next = hero.rank.next, next.threshold - record.xp <= 15 {
                facts.nearRank = (hero.name, next.threshold - record.xp, next.title)
            }
        }
        if let captive = army.army.captives.min(by: { $0.key.rawValue < $1.key.rawValue }),
           let rival = MatchController.Level(rawValue: captive.value)?.rival.name {
            facts.captive = (army.displayName(of: captive.key), rival)
        }
        if let lastGame {
            facts.daysSinceGame = calendar.dateComponents([.day], from: calendar.startOfDay(for: lastGame),
                                                          to: calendar.startOfDay(for: now)).day
        }
        return facts
    }
}

/// Opening Today's Move from outside the game screen: the widget (chessgamekiller://daily) and
/// a tapped reminder. The game screen listens and opens it.
@MainActor
enum DailyLink {
    static let url = URL(string: "chessgamekiller://daily")!
    static let notification = Notification.Name("ChessGameKiller.openDailyMove")
    /// Asked for before the game screen was there to hear it: it opens once it appears.
    static var pending = false

    nonisolated static func matches(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "chessgamekiller" else { return false }
        if url.host?.lowercased() == "daily" { return true }
        return url.pathComponents.filter { $0 != "/" }.first?.lowercased() == "daily"
    }

    static func open() {
        pending = true
        NotificationCenter.default.post(name: notification, object: nil)
    }
}

/// Opens Today's Move when a reminder is tapped, a friend's game when its phone alert is, and the
/// owner's page when a report's alert is.
final class DailyNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = DailyNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier
        let info = response.notification.request.content.userInfo
        Task { @MainActor in
            if id.hasPrefix(DailyReminders.idPrefix) {
                DailyLink.open()
            } else if let code = PhoneAlertLink.code(in: info) {
                // A phone alert about a friend's game (PhoneAlerts): open that game.
                PhoneAlertLink.open(code)
            } else if PhoneAlertLink.isReport(info) {
                _ = await UIApplication.shared.open(PhoneAlertLink.reportsPage)
            }
            completionHandler()
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // The player is in the app already: no system banner over the game. The app shows its own
        // small banner instead: a challenge with the friend's face, a move or an accepted game by
        // its words ("Maria moved"), looked up and shown right away (ChallengeHost).
        let content = notification.request.content
        // A report has no banner of the app's own, so the phone shows it (on the owner's phone only).
        if PhoneAlertLink.isReport(content.userInfo) { return completionHandler([.banner, .list, .sound]) }
        if let code = PhoneAlertLink.code(in: content.userInfo) {
            let kind = content.userInfo["kind"] as? String
            let title = content.title
            let body = content.body
            Task { @MainActor in
                var info: [String: String] = [
                    PhoneAlertLink.ArrivedKey.code: code,
                    PhoneAlertLink.ArrivedKey.title: title,
                    PhoneAlertLink.ArrivedKey.body: body,
                ]
                if let kind { info[PhoneAlertLink.ArrivedKey.kind] = kind }
                NotificationCenter.default.post(name: PhoneAlertLink.arrivedNotification, object: nil, userInfo: info)
            }
        }
        completionHandler([])
    }
}
