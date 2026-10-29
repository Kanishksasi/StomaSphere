import Foundation
import UserNotifications

struct ReminderPlan: Equatable {
    let identifier: String
    let hour: Int
    let minute: Int
}
enum ReminderPlanner {
    static let prefix = "stomasphere.log."
    static func plans(enabled: Bool, times: [ReminderTime]) -> [ReminderPlan] {
        guard enabled else { return [] }
        return CareRules.normalizedReminders(times).map { .init(identifier: prefix + String($0.minuteOfDay), hour: $0.hour, minute: $0.minute) }
    }
}
@MainActor final class ReminderService {
    static let shared = ReminderService()
    private let center = UNUserNotificationCenter.current()
    func isAuthorized() async -> Bool {
        if AppRuntime.isolatedDemo { return true }
        let status = await center.notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional || status == .ephemeral
    }
    func apply(enabled: Bool, times: [ReminderTime]) async throws -> Bool {
        if AppRuntime.isolatedDemo { return true }
        let generation = NotebookLifecycle.generation
        if enabled {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            guard granted else { return false }
        }
        let previous = await center.pendingNotificationRequests()
        guard generation == NotebookLifecycle.generation else { throw CancellationError() }
        center.removePendingNotificationRequests(withIdentifiers: previous.map(\.identifier).filter { $0.hasPrefix(ReminderPlanner.prefix) })
        center.removeDeliveredNotifications(withIdentifiers: previous.map(\.identifier).filter { $0.hasPrefix(ReminderPlanner.prefix) })
        do {
            for plan in ReminderPlanner.plans(enabled: enabled, times: times) {
                let content = UNMutableNotificationContent()
                content.title = "A little check-in"
                content.body = "Take a moment to open your care notebook."
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: plan.hour, minute: plan.minute), repeats: true)
                try await center.add(UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger))
                guard generation == NotebookLifecycle.generation else {
                    center.removePendingNotificationRequests(withIdentifiers: [plan.identifier]); center.removeDeliveredNotifications(withIdentifiers: [plan.identifier]); throw CancellationError()
                }
            }
        } catch {
            let current = await center.pendingNotificationRequests()
            center.removePendingNotificationRequests(withIdentifiers: current.map(\.identifier).filter { $0.hasPrefix(ReminderPlanner.prefix) })
            throw error
        }
        return true
    }
}
