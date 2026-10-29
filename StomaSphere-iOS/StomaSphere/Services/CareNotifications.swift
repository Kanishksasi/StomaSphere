import Foundation
import Observation
import SwiftData
import UserNotifications

@MainActor protocol CareNotificationClient {
    func authorized(requestPermission: Bool) async throws -> Bool
    func pending() async -> Set<String>
    func delivered() async -> Set<String>
    func cancelPending(_ ids: Set<String>)
    func removeDelivered(_ ids: Set<String>)
    func add(_ notice: CareNotice, at: Date) async throws
}
@MainActor final class SystemCareNotificationClient: CareNotificationClient {
    private let center = UNUserNotificationCenter.current()
    func authorized(requestPermission: Bool) async throws -> Bool {
        if requestPermission { return try await center.requestAuthorization(options: [.alert, .sound]) }
        let status = await center.notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional || status == .ephemeral
    }
    func pending() async -> Set<String> { Set(await center.pendingNotificationRequests().map(\.identifier)) }
    func delivered() async -> Set<String> { Set(await center.deliveredNotifications().map { $0.request.identifier }) }
    func cancelPending(_ ids: Set<String>) { center.removePendingNotificationRequests(withIdentifiers: Array(ids)) }
    func removeDelivered(_ ids: Set<String>) { center.removeDeliveredNotifications(withIdentifiers: Array(ids)) }
    func add(_ notice: CareNotice, at: Date) async throws {
        let content = UNMutableNotificationContent()
        content.title = notice.kind == .change ? "A little care check-in" : "A supply check-in"
        content.body = "A reminder is ready in your care notebook."
        content.sound = .default
        var calendar = Calendar.current; calendar.timeZone = .current
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: at)
        components.timeZone = calendar.timeZone
        try await center.add(UNNotificationRequest(identifier: notice.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
    }
}
@MainActor @Observable final class CareNotificationCoordinator {
    static let shared = CareNotificationCoordinator(client: AppRuntime.isolatedDemo ? SimulatedCareNotificationClient() : SystemCareNotificationClient())
    private(set) var message: String?
    @ObservationIgnored private let client: any CareNotificationClient
    @ObservationIgnored private var tail: Task<Void, Never>?
    init(client: any CareNotificationClient) { self.client = client }
    func refresh(profile: CareProfile, context: ModelContext, requestPermission: Bool = false, now: Date? = nil) async {
        let generation = NotebookLifecycle.generation
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            guard generation == NotebookLifecycle.generation else { return }
            await reconcile(profile: profile, context: context, requestPermission: requestPermission, now: now)
        }
        tail = task; await task.value
    }
    private func reconcile(profile: CareProfile, context: ModelContext, requestPermission: Bool, now: Date?) async {
        let generation = NotebookLifecycle.generation
        do {
            let prefs = try context.fetch(FetchDescriptor<CarePreferences>()).first
            let enabled = prefs?.notificationsEnabled ?? false
            let pending = await client.pending(), delivered = await client.delivered()
            let permitted: Bool
            var permissionCheckFailed = false
            do { permitted = try await client.authorized(requestPermission: requestPermission && enabled) }
            catch { permitted = false; permissionCheckFailed = true }
            guard generation == NotebookLifecycle.generation else { return }
            let schedules = try context.fetch(FetchDescriptor<ApplianceSchedule>())
            let supplies = try context.fetch(FetchDescriptor<SupplyItem>())
            let changes = try context.fetch(FetchDescriptor<ApplianceChange>())
            var desired: [CareNotice] = []
            for schedule in schedules where schedule.system == profile.system {
                let due = try schedule.nextDue(changes)
                desired.append(.init(id: CareNotificationPlanner.changeID(key: schedule.key, due: due), key: schedule.key, kind: .change, due: due, alreadyScheduled: schedule.notifiedDue == due))
            }
            for item in supplies where item.system == profile.system {
                if let episode = item.lowEpisode, let since = item.lowSince {
                    desired.append(.init(id: CareNotificationPlanner.reorderID(key: item.key, episode: episode), key: item.key, kind: .reorder, due: since.addingTimeInterval(ApplianceContent.notificationDelay), alreadyScheduled: item.notifiedEpisode == episode, episode: episode))
                }
            }
            let allowed = prefs?.notificationsEnabled == true && permitted
            let diff = CareNotificationPlanner.diff(desired: desired, pending: pending, delivered: delivered, allowed: allowed)
            client.cancelPending(diff.cancelPending); client.removeDelivered(diff.removeDelivered)
            if !allowed {
                for s in schedules { s.notifiedDue = nil }; for s in supplies { s.notifiedEpisode = nil }
                if context.hasChanges { try context.save() }
                message = permissionCheckFailed ? "Care reminders could not be checked. Your entries are kept; open Care again to retry." : enabled ? "Care reminders need notification permission. Your entries and in-app due dates still work." : "Appliance and reorder notifications are off."
                return
            }
            for notice in desired {
                if diff.add.contains(where: { $0.id == notice.id }) { try await client.add(notice, at: CareNotificationPlanner.deliveryDate(due: notice.due, now: now ?? Date())) }
                guard generation == NotebookLifecycle.generation else { client.cancelPending([notice.id]); client.removeDelivered([notice.id]); return }
                // Persist acknowledgements only if this candidate still represents current data.
                if prefs?.notificationsEnabled == true {
                    if notice.kind == .change, let schedule = schedules.first(where: { $0.key == notice.key && $0.system == profile.system }) {
                        let latest = try context.fetch(FetchDescriptor<ApplianceChange>())
                        if try schedule.nextDue(latest) == notice.due { schedule.notifiedDue = notice.due }
                    } else if notice.kind == .reorder, let item = supplies.first(where: { $0.key == notice.key && $0.system == profile.system }), item.lowEpisode == notice.episode { item.notifiedEpisode = notice.episode }
                    if context.hasChanges { try context.save() }
                }
            }
            message = "Local care reminders are up to date."
        } catch {
            // Saved care mutations are separate from notification delivery and remain intact.
            message = "Your saved care entries are kept, but reminders could not all be updated. Open Care again to retry."
        }
    }
}

// Demo/test launches have their own in-memory queue; they cannot cancel real alerts.
@MainActor final class SimulatedCareNotificationClient: CareNotificationClient {
    private var ids = Set<String>()
    func authorized(requestPermission: Bool) async throws -> Bool { true }
    func pending() async -> Set<String> { ids }
    func delivered() async -> Set<String> { [] }
    func cancelPending(_ ids: Set<String>) { self.ids.subtract(ids) }
    func removeDelivered(_ ids: Set<String>) {}
    func add(_ notice: CareNotice, at: Date) async throws { ids.insert(notice.id) }
}
