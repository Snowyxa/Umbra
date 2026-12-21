import Foundation
import UserNotifications

/// A phone alarm two minutes after the band's, as a safety net: if the band's alarm doesn't fire
/// (band not reached, wrong band clock, empty battery), the phone still rings with sound.
enum AlarmBackup {
    static let identifier = "umbra.alarm.backup"
    static let delay: TimeInterval = 2 * 60

    /// Asks once for permission to show alerts with sound.
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Replaces the backup with one at `bandAlarm` + 2 minutes, or removes it (nil).
    static func schedule(bandAlarm: Date?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard let bandAlarm else { return }
        let fireAt = bandAlarm.addingTimeInterval(delay)
        guard fireAt > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = "Wake up"
        content.body = "Umbra alarm (backup for your band)."
        content.sound = .defaultCritical
        content.interruptionLevel = .timeSensitive
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireAt)
        let request = UNNotificationRequest(identifier: identifier, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        center.add(request) { error in
            if let error { AppLog.error("Alarm backup not scheduled: \(error.localizedDescription)", "alarm") }
        }
    }
}
