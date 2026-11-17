import Foundation
import SwiftData
import Observation
import Security
import UserNotifications

@MainActor enum NotebookLifecycle { static var generation = UUID() }

@MainActor @Observable final class NotebookDeletion {
    static let shared = NotebookDeletion()
    private(set) var pending: Bool
    private(set) var busy = false
    private(set) var error: String?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let credentials: () throws -> Void
    @ObservationIgnored private let exports: () throws -> Void
    @ObservationIgnored private let notifications: () -> Void
    @ObservationIgnored private let photos: PhotoJournalService
    private static let pendingKey = "notebookDeletionPending"
    init(defaults: UserDefaults = .standard, photos: PhotoJournalService? = nil,
         credentials: (() throws -> Void)? = nil, exports: (() throws -> Void)? = nil, notifications: (() -> Void)? = nil) {
        self.defaults = defaults; self.pending = defaults.bool(forKey: Self.pendingKey); self.photos = photos ?? .shared
        self.credentials = credentials ?? {
            GuidanceCoordinator.shared.cancel(); ParentGate.shared.lock()
            if !AppRuntime.isolatedDemo {
                for service in ["edu.stomasphere.prototype.guidance", "edu.stomasphere.prototype.parent"] {
                    let status = SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrSynchronizable as String: false] as CFDictionary)
                    guard status == errSecSuccess || status == errSecItemNotFound else { throw PhotoError.storageUnavailable }
                }
            }
        }
        self.exports = exports ?? { try ReportService.shared.eraseAll(); try PhotoJournalService.shared.eraseExports() }
        self.notifications = notifications ?? {
            if !AppRuntime.isolatedDemo {
                let center = UNUserNotificationCenter.current()
                center.removeAllPendingNotificationRequests(); center.removeAllDeliveredNotifications()
            }
        }
    }
    func erase(context: ModelContext) {
        guard !busy else { return }; busy = true; error = nil
        NotebookLifecycle.generation = UUID()
        pending = true; defaults.set(true, forKey: Self.pendingKey)
        defer { busy = false }
        do {
            notifications()
            try credentials()
            try exports()
            try eraseRecords(context: context)
            photos.reconcile(context: context)
            guard photos.available, !photos.cleanupPending else { throw PhotoError.cleanupPending }
            pending = false; defaults.removeObject(forKey: Self.pendingKey)
        } catch {
            context.rollback()
            self.error = "Deletion is unfinished. Unlock your device and retry. Your notebook stays closed until local cleanup completes. Copies already exported to other apps or devices must be deleted there."
        }
    }
    private func eraseRecords(context: ModelContext) throws {
        for entry in try context.fetch(FetchDescriptor<PhotoEntry>()) { entry.pendingDeletion = true }
        for entry in try context.fetch(FetchDescriptor<OutputPhoto>()) { entry.pendingDeletion = true }
        func remove<T: PersistentModel>(_ type: T.Type) throws { for entry in try context.fetch(FetchDescriptor<T>()) { context.delete(entry) } }
        try remove(GuidanceRecord.self); try remove(AIConsent.self)
        try remove(RewardEvent.self); try remove(RewardPrize.self); try remove(RewardSettings.self)
        try remove(SupplyCount.self); try remove(SupplyItem.self); try remove(ApplianceChange.self)
        try remove(ApplianceSchedule.self); try remove(CarePreferences.self)
        try remove(IntakeEntry.self); try remove(OutputEntry.self); try remove(CareGoal.self); try remove(CareProfile.self)
        try remove(MealPhoto.self); try remove(MealPlanRule.self)
        try context.save()
    }
}
