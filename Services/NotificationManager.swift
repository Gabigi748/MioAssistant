import Foundation
import UserNotifications

/// Manages all local push notifications for 小澪醬.
///
/// Responsibilities:
/// - Request notification authorization (.alert, .sound, .badge)
/// - Schedule one-shot reminders, weekly fixed reminders, and course pre-class alerts
/// - Clear and rebuild all notifications when reminder data changes
///
/// Uses stable identifier prefixes to manage notification lifecycle:
/// - `reminder_`  — one-shot date-specific reminders
/// - `fixed_`     — weekly repeating reminders
/// - `course_`    — course pre-class (10 min before) weekly alerts
final class NotificationManager: @unchecked Sendable {

    static let shared = NotificationManager()
    private let center = UNUserNotificationCenter.current()

    /// Taipei time zone (UTC+8), used for all trigger date components.
    private let taipeiTZ = TimeZone(identifier: "Asia/Taipei")!

    private init() {}

    // MARK: - Authorization

    /// Request notification permissions. Returns `true` if granted.
    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            return granted
        } catch {
            return false
        }
    }

    /// Query the current authorization status.
    func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await center.notificationSettings()
        return settings.authorizationStatus
    }

    /// Schedule a test notification that fires in 5 seconds.
    func scheduleTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "小澪提醒"
        content.body = "🌸 測試通知成功～通知功能正常運作中！"
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(
            identifier: "test_\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        center.add(request)
    }

    // MARK: - Sync All Notifications

    /// Removes all previously scheduled notifications and rebuilds them from current data.
    ///
    /// - Parameters:
    ///   - reminders: One-shot date-specific reminders.
    ///   - fixedReminders: Weekly repeating reminders (only those with `on == true` are scheduled).
    ///   - courses: All courses (used for 10-min pre-class alerts).
    func syncReminders(
        reminders: [Reminder],
        fixedReminders: [FixedReminder],
        courses: [Course]
    ) {
        // Remove all existing managed notifications then re-add.
        center.removeAllPendingNotificationRequests()

        for reminder in reminders {
            scheduleOneShot(reminder)
        }

        for fixed in fixedReminders where fixed.on {
            scheduleFixed(fixed)
        }

        for course in courses {
            scheduleCourseAlert(course)
        }
    }

    // MARK: - One-shot Reminder

    private func scheduleOneShot(_ reminder: Reminder) {
        guard let dateComponents = dateComponents(from: reminder.date, time: reminder.time) else { return }

        // Skip if the reminder time is already in the past (Taipei TZ)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = taipeiTZ
        if let targetDate = cal.date(from: dateComponents), targetDate <= Date() {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "小澪提醒"
        content.body = "⏰ \(reminder.name)～時間到囉！"
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: false)
        let request = UNNotificationRequest(
            identifier: "reminder_\(reminder.id)",
            content: content,
            trigger: trigger
        )
        center.add(request)
    }

    // MARK: - Fixed Weekly Reminder

    private func scheduleFixed(_ fixed: FixedReminder) {
        guard let (hour, minute) = parseTime(fixed.time) else { return }

        var dc = DateComponents()
        dc.timeZone = taipeiTZ
        dc.hour = hour
        dc.minute = minute

        // day == -1 → every day (omit weekday so trigger fires daily)
        // day >= 0  → specific weekday (PWA 0=Sunday; iOS weekday 1=Sunday → +1)
        if fixed.day >= 0 {
            dc.weekday = fixed.day + 1
        }

        let content = UNMutableNotificationContent()
        content.title = "小澪提醒"
        content.body = fixed.day == -1
            ? "📋 \(fixed.name)～每天固定提醒喔！"
            : "📋 \(fixed.name)～每週固定提醒喔！"
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
        let request = UNNotificationRequest(
            identifier: "fixed_\(fixed.id)",
            content: content,
            trigger: trigger
        )
        center.add(request)
    }

    // MARK: - Course Pre-class Alert (10 min before start)

    private func scheduleCourseAlert(_ course: Course) {
        guard let (hour, minute) = parseTime(course.start) else { return }

        // Subtract 10 minutes
        var alertMinute = minute - 10
        var alertHour = hour
        if alertMinute < 0 {
            alertMinute += 60
            alertHour -= 1
        }
        if alertHour < 0 { alertHour += 24 }

        // Course.day is a String "0"-"6" (0=Sunday); iOS weekday 1=Sunday → +1
        let iosWeekday = course.dayInt + 1

        var dc = DateComponents()
        dc.timeZone = taipeiTZ
        dc.weekday = iosWeekday
        dc.hour = alertHour
        dc.minute = alertMinute

        let content = UNMutableNotificationContent()
        content.title = "該上課囉～"
        let roomStr = (course.room != nil && !course.room!.isEmpty) ? "（\(course.room!)）" : ""
        content.body = "\(course.name)\(roomStr) 10 分鐘後開始！快準備好～"
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
        let request = UNNotificationRequest(
            identifier: "course_\(course.id)",
            content: content,
            trigger: trigger
        )
        center.add(request)
    }

    // MARK: - Helpers

    /// Parse `"YYYY-MM-DD"` + `"HH:MM"` into `DateComponents` (Taipei TZ, non-repeating).
    private func dateComponents(from dateStr: String, time timeStr: String) -> DateComponents? {
        let dateParts = dateStr.split(separator: "-")
        guard dateParts.count == 3,
              let year = Int(dateParts[0]),
              let month = Int(dateParts[1]),
              let day = Int(dateParts[2]),
              let (hour, minute) = parseTime(timeStr) else { return nil }

        var dc = DateComponents()
        dc.timeZone = taipeiTZ
        dc.year = year
        dc.month = month
        dc.day = day
        dc.hour = hour
        dc.minute = minute
        return dc
    }

    /// Parse `"HH:MM"` → (hour, minute).
    private func parseTime(_ time: String) -> (Int, Int)? {
        let parts = time.split(separator: ":")
        guard parts.count == 2,
              let h = Int(parts[0]),
              let m = Int(parts[1]) else { return nil }
        return (h, m)
    }
}
