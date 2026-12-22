import Foundation
import UIKit
import UserNotifications
import UmbraKit

/// Sends Umbra's few notifications. When to send is decided in UmbraKit (`NoticeRules`, tested);
/// this only talks to iOS.
@MainActor
final class NoticeCenter {
    /// What's switched on in Settings.
    var enabled: Set<Notice> = Notice.defaults {
        didSet {
            guard enabled != oldValue else { return }
            if !enabled.contains(.umbraClosed) { stopWatching() }
            if !enabled.contains(.bedtime) { remove(Self.id(.bedtime)) }
        }
    }

    private var center: UNUserNotificationCenter { .current() }
    private var lastArmed = Date.distantPast
    private static let silentID = "umbra.notice.silent"
    private static let batteryWarnedKey = "umbra.notice.batteryWarned"
    private static let morningKey = "umbra.notice.morningDay"

    private static func id(_ notice: Notice) -> String { "umbra.notice.\(notice.rawValue)" }

    // MARK: Umbra closed

    /// A "dead man's switch": every few minutes of incoming data push this notification three hours
    /// further away. If Umbra stops for whatever reason, nothing pushes it any more and iOS shows it.
    func dataArrived(now: Date = Date()) {
        guard !AppModel.isUITesting, enabled.contains(.umbraClosed), now.timeIntervalSince(lastArmed) > 1200 else { return }
        lastArmed = now
        add(Self.silentID, NoticeRules.silent, after: NoticeRules.silentAfter, sound: false)
    }

    /// The band went out of range (or was unpaired): that isn't Umbra's fault, so no notification.
    func stopWatching() {
        lastArmed = .distantPast
        remove(Self.silentID)
    }

    /// iOS is closing Umbra (swiped away). There's about a second to hand over one last notification.
    func appIsClosing() {
        guard !AppModel.isUITesting, enabled.contains(.umbraClosed) else { return }
        center.removePendingNotificationRequests(withIdentifiers: [Self.silentID])
        let done = DispatchSemaphore(value: 0)
        center.add(Self.request(Self.id(.umbraClosed), NoticeRules.closed, after: 2, sound: true)) { @Sendable _ in done.signal() }
        _ = done.wait(timeout: .now() + 1)
    }

    /// Umbra is open again: old "closed" messages are no longer true.
    func appOpened() {
        remove(Self.id(.umbraClosed))
        center.removeDeliveredNotifications(withIdentifiers: [Self.silentID])
    }

    // MARK: Battery

    func battery(percent: Double, isCharging: Bool) {
        guard !AppModel.isUITesting else { return }
        let defaults = UserDefaults.standard
        let result = NoticeRules.battery(percent: percent, isCharging: isCharging,
                                         warned: defaults.object(forKey: Self.batteryWarnedKey) as? Int)
        if let warned = result.warned { defaults.set(warned, forKey: Self.batteryWarnedKey) } else { defaults.removeObject(forKey: Self.batteryWarnedKey) }
        if result.warn != nil, enabled.contains(.batteryLow) {
            add(Self.id(.batteryLow), NoticeRules.batteryMessage(percent: percent), after: 1, sound: true)
        }
    }

    // MARK: Morning

    func morningIsDone(for day: DayKey) -> Bool {
        UserDefaults.standard.string(forKey: Self.morningKey) == day.description
    }

    /// Sends the morning message, or just remembers it when you're already looking at Umbra.
    func morning(_ message: Notice.Message, day: DayKey) {
        UserDefaults.standard.set(day.description, forKey: Self.morningKey)
        guard UIApplication.shared.applicationState != .active else { return }
        add(Self.id(.morning), message, after: 1, sound: true)
    }

    // MARK: Bedtime

    func bedtime(_ bedtime: Date?, label: String) {
        guard !AppModel.isUITesting else { return }
        guard enabled.contains(.bedtime), let bedtime, let at = NoticeRules.bedtimeReminder(bedtime: bedtime, now: Date()) else {
            remove(Self.id(.bedtime))
            return
        }
        add(Self.id(.bedtime), .init(title: "Bed at \(label)", body: "Half an hour to wind down."),
            after: at.timeIntervalSinceNow, sound: true)
    }

    // MARK: Talking to iOS

    private func add(_ id: String, _ message: Notice.Message, after seconds: TimeInterval, sound: Bool) {
        center.add(Self.request(id, message, after: seconds, sound: sound)) { @Sendable error in
            if let error { AppLog.error("Notification not scheduled: \(error.localizedDescription)", "notices") }
        }
    }

    /// The same id replaces the earlier one, so nothing ever piles up.
    private static func request(_ id: String, _ message: Notice.Message, after seconds: TimeInterval, sound: Bool) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        if sound { content.sound = .default }
        return UNNotificationRequest(identifier: id, content: content,
                                     trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false))
    }

    private func remove(_ id: String) {
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}
