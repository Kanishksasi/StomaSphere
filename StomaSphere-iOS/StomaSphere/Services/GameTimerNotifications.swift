import Foundation
import Observation
import SwiftData
import UserNotifications

@MainActor protocol GameTimerNoticeClient {
    func allowed(request: Bool) async throws -> Bool
    func identifiers() async -> Set<String>
    func cancel(_ ids: Set<String>)
    func add(id: String, end: Date, now: Date) async throws
}
@MainActor final class SystemGameTimerNotices: GameTimerNoticeClient {
    private let center = UNUserNotificationCenter.current()
    func allowed(request: Bool) async throws -> Bool {
        if request { return try await center.requestAuthorization(options: [.alert, .sound]) }
        let status = await center.notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional || status == .ephemeral
    }
    func identifiers() async -> Set<String> { let pending = await center.pendingNotificationRequests(); let delivered = await center.deliveredNotifications(); return Set(pending.map(\.identifier) + delivered.map { $0.request.identifier }) }
    func cancel(_ ids: Set<String>) { center.removePendingNotificationRequests(withIdentifiers: Array(ids)); center.removeDeliveredNotifications(withIdentifiers: Array(ids)) }
    func add(id: String, end: Date, now: Date) async throws {
        let content = UNMutableNotificationContent(); content.title = "Play timer finished"; content.body = "Time for a pause. Check in with your parent."; content.sound = .default
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSince(now)), repeats: false)))
    }
}
@MainActor final class MemoryGameTimerNotices: GameTimerNoticeClient {
    var ids = Set<String>()
    func allowed(request: Bool) async throws -> Bool { true }
    func identifiers() async -> Set<String> { ids }
    func cancel(_ ids: Set<String>) { self.ids.subtract(ids) }
    func add(id: String, end: Date, now: Date) async throws { ids.insert(id) }
}
@MainActor @Observable final class GameTimerNotifications {
    static let shared = GameTimerNotifications(client: AppRuntime.isolatedDemo ? MemoryGameTimerNotices() : SystemGameTimerNotices())
    static let prefix = "stomasphere.game."
    private(set) var message: String?
    @ObservationIgnored private let client: any GameTimerNoticeClient
    @ObservationIgnored private var tail: Task<Void, Never>?
    init(client: any GameTimerNoticeClient) { self.client = client }
    func refresh(profile: UUID, context: ModelContext, request: Bool = false, now: Date? = nil) async {
        let generation = NotebookLifecycle.generation
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            guard generation == NotebookLifecycle.generation else { return }
            do {
                let allowed: Bool
                var permissionFailed = false
                do { allowed = try await client.allowed(request: request) } catch { allowed = false; permissionFailed = true }
                let existing = await client.identifiers().filter { $0.hasPrefix(Self.prefix) }
                guard generation == NotebookLifecycle.generation else { return }
                let row = try context.fetch(FetchDescriptor<RewardSettings>()).first { $0.profileID == profile }
                let current = now ?? Date()
                let desired: String?
                if allowed, let row, row.enabled, let id = row.timerID, RewardRules.remaining(start: row.timerStart, end: row.timerEnd, now: current) > 0 { desired = Self.prefix + id.uuidString } else { desired = nil }
                client.cancel(existing.subtracting(desired.map { [$0] } ?? []))
                if let desired, !existing.contains(desired), let end = row?.timerEnd {
                    try await client.add(id: desired, end: end, now: current)
                    guard generation == NotebookLifecycle.generation else { client.cancel([desired]); return }
                    if row?.timerID.map({ Self.prefix + $0.uuidString }) != desired { client.cancel([desired]) }
                }
                message = permissionFailed ? "Timer alerts could not be checked. Reopen Rewards to retry; your timer is kept." : allowed ? nil : "Timer stays visible here. Background alerts need iOS notification permission."
            } catch { message = "The play timer is kept, but its alert could not be scheduled. Reopen Rewards to retry." }
        }
        tail = task; await task.value
    }
}
