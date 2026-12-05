import Foundation
import UserNotifications
import PushupCore

@MainActor
final class ReminderService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderService()
    private let center = UNUserNotificationCenter.current()
    private var generation = 0
    override init() { super.init(); center.delegate = self }
    func requestPermission() async throws -> Bool { try await center.requestAuthorization(options: [.alert, .sound, .badge]) }
    func refresh(_ state: AppSnapshot, now: Date = Date()) async {
        generation += 1; let requestGeneration = generation
        let pending = await center.pendingNotificationRequests()
        guard requestGeneration == generation else { return }
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("workout.") })
        guard state.preferences.notificationsEnabled else { return }
        let settings = await center.notificationSettings()
        guard requestGeneration == generation, [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
        let calendar = Calendar.current
        // At most 28 one-shot requests, below iOS's 64-request limit. Refresh on app open,
        // significant time changes, saved workouts and plan edits; cancel today's alert after training.
        for offset in 0..<28 {
            guard requestGeneration == generation else { return }
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { continue }
            let isoDay = (calendar.component(.weekday, from: day) + 5) % 7 + 1
            guard let plan = state.dailyPlans.first(where: { $0.dayOfWeek == isoDay && $0.isEnabled }), let time = plan.timeComponents,
                  let fireDate = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day), fireDate > now else { continue }
            if offset == 0 && Metrics.today(state.sessions, now: now) > 0 { continue }
            let content = UNMutableNotificationContent()
            content.title = "Time for your push-ups"
            content.body = "Your plan is \(plan.dailyTarget) reps today. Take it one set at a time."
            content.sound = .default; content.userInfo = ["route": "workout"]
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let id = "workout.\(components.year!)-\(components.month!)-\(components.day!)"
            let request = UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            try? await center.add(request)
        }
    }
    func sendTest() async throws {
        guard try await requestPermission() else { throw NSError(domain: "Reminders", code: 1, userInfo: [NSLocalizedDescriptionKey: "Allow notifications in iPhone Settings to receive reminders."]) }
        let content = UNMutableNotificationContent(); content.title = "Pushup Club"; content.body = "Your training reminders are ready."; content.sound = .default
        try await center.add(UNNotificationRequest(identifier: "workout.test", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)))
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                           withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
