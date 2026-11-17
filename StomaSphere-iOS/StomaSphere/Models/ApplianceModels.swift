import Foundation
import SwiftData

@Model final class CarePreferences {
    @Attribute(.unique) var key: String
    var activeSystemRaw: String
    var notificationsEnabled: Bool
    var revision: Int = 0
    init(system: ApplianceSystem) { key = "care"; activeSystemRaw = system.rawValue; notificationsEnabled = true }
}
@Model final class ApplianceSchedule {
    @Attribute(.unique) var key: String
    var systemRaw: String
    var itemRaw: String
    var intervalValue: Int
    var startedAt: Date
    var notifiedDue: Date?
    init(rule: ApplianceRule, startedAt: Date) {
        key = rule.id; systemRaw = rule.system.rawValue; itemRaw = rule.item.rawValue
        intervalValue = rule.defaultValue; self.startedAt = startedAt
    }
    var system: ApplianceSystem { ApplianceSystem(rawValue: systemRaw) ?? .twoPiece }
    var item: CareItem { CareItem(rawValue: itemRaw) ?? .pouch }
    func lastChange(_ changes: [ApplianceChange]) -> ChangeSnapshot? { ApplianceRules.latestChange(key: key, since: startedAt, changes: changes.map(\.snapshot)) }
    func nextDue(_ changes: [ApplianceChange], calendar: Calendar = .current) throws -> Date {
        try ApplianceRules.due(from: lastChange(changes)?.at ?? startedAt, value: intervalValue, system: system, item: item, calendar: calendar)
    }
}
@Model final class SupplyItem {
    @Attribute(.unique) var key: String
    var systemRaw: String
    var itemRaw: String
    var lowThreshold: Int
    var lowEpisode: UUID?
    var lowSince: Date?
    var notifiedEpisode: UUID?
    init(rule: ApplianceRule) { key = rule.id; systemRaw = rule.system.rawValue; itemRaw = rule.item.rawValue; lowThreshold = ApplianceContent.defaultThreshold }
    var item: CareItem { CareItem(rawValue: itemRaw) ?? .pouch }
    var system: ApplianceSystem { ApplianceSystem(rawValue: systemRaw) ?? .twoPiece }
    func stock(counts: [SupplyCount], changes: [ApplianceChange]) -> StockStatus { ApplianceRules.stock(key: key, threshold: lowThreshold, counts: counts.map(\.snapshot), changes: changes.map(\.snapshot)) }
}
@Model final class ApplianceChange {
    @Attribute(.unique) var id: UUID
    var systemRaw: String
    var itemRaw: String
    var timestamp: Date
    var recordedAt: Date
    var revision: Int = 0
    var isSample: Bool
    init(system: ApplianceSystem, item: CareItem, timestamp: Date, recordedAt: Date = Date(), isSample: Bool = false) {
        id = UUID(); systemRaw = system.rawValue; itemRaw = item.rawValue
        self.timestamp = timestamp; self.recordedAt = recordedAt; self.isSample = isSample
    }
    var system: ApplianceSystem { ApplianceSystem(rawValue: systemRaw) ?? .twoPiece }
    var item: CareItem { get { CareItem(rawValue: itemRaw) ?? .pouch } set { itemRaw = newValue.rawValue } }
    var key: String { ApplianceRules.key(system, item) }
    var snapshot: ChangeSnapshot { .init(id: id, key: key, at: timestamp, recordedAt: recordedAt, revision: revision) }
}
enum StockCountKind: String, CaseIterable, Identifiable { case monthly = "Monthly count", adjustment = "Manual adjustment"; var id: String { rawValue } }
@Model final class SupplyCount {
    @Attribute(.unique) var id: UUID
    var supplyKey: String
    var count: Int
    var countedAt: Date
    var recordedAt: Date
    var revision: Int = 0
    var kindRaw: String
    var isSample: Bool
    init(key: String, count: Int, countedAt: Date, kind: StockCountKind, recordedAt: Date = Date(), isSample: Bool = false) {
        id = UUID(); supplyKey = key; self.count = count; self.countedAt = countedAt
        self.recordedAt = recordedAt; kindRaw = kind.rawValue; self.isSample = isSample
    }
    var snapshot: CountSnapshot { .init(id: id, key: supplyKey, at: countedAt, recordedAt: recordedAt, revision: revision, count: count) }
}
enum CareSchema {
    static var schema: Schema { Schema([CareProfile.self, IntakeEntry.self, OutputEntry.self, CarePreferences.self, ApplianceSchedule.self, ApplianceChange.self, SupplyItem.self, SupplyCount.self, PhotoEntry.self, OutputPhoto.self, AIConsent.self, GuidanceRecord.self, RewardSettings.self, RewardPrize.self, RewardEvent.self, CareGoal.self, MealPhoto.self, MealPlanRule.self]) }
}
