import Foundation
import SwiftData

@MainActor enum CareStore {
    static func prepare(profile: CareProfile, context: ModelContext, now: Date = Date()) throws {
        let prefs = try context.fetch(FetchDescriptor<CarePreferences>()).first
        if prefs == nil { context.insert(CarePreferences(system: profile.system)) }
        let switching = prefs.map { $0.activeSystemRaw != profile.systemRaw } ?? false
        let schedules = try context.fetch(FetchDescriptor<ApplianceSchedule>())
        let supplies = try context.fetch(FetchDescriptor<SupplyItem>())
        for rule in ApplianceContent.rules {
            if !schedules.contains(where: { $0.key == rule.id }) { context.insert(ApplianceSchedule(rule: rule, startedAt: now)) }
            if !supplies.contains(where: { $0.key == rule.id }) { context.insert(SupplyItem(rule: rule)) }
        }
        if switching {
            for schedule in try context.fetch(FetchDescriptor<ApplianceSchedule>()) where schedule.system == profile.system {
                schedule.startedAt = now; schedule.notifiedDue = nil
            }
            for supply in try context.fetch(FetchDescriptor<SupplyItem>()) where supply.system != profile.system { supply.notifiedEpisode = nil }
            prefs?.activeSystemRaw = profile.systemRaw
        }
        try refreshEpisodes(context: context, now: now)
    }
    static func bootstrap(profile: CareProfile, context: ModelContext, now: Date = Date()) throws {
        do { try prepare(profile: profile, context: context, now: now); if context.hasChanges { try context.save() } }
        catch { context.rollback(); throw error }
    }
    @discardableResult static func record(system: ApplianceSystem, item: CareItem, at: Date, context: ModelContext, now: Date = Date()) throws -> ApplianceChange {
        guard at <= now else { throw ApplianceError.invalidDate }
        guard ApplianceRules.rule(system: system, item: item) != nil else { throw ApplianceError.invalidItem }
        let entry = ApplianceChange(system: system, item: item, timestamp: at, recordedAt: now)
        let prefs = try context.fetch(FetchDescriptor<CarePreferences>()).first
        entry.revision = (prefs?.revision ?? 0) + 1
        try transact(context: context, now: now) {
            entry.revision = try nextRevision(context); context.insert(entry)
        }
        return entry
    }
    static func edit(_ entry: ApplianceChange, item: CareItem, at: Date, context: ModelContext, now: Date = Date()) throws {
        guard at <= now else { throw ApplianceError.invalidDate }
        guard ApplianceRules.rule(system: entry.system, item: item) != nil else { throw ApplianceError.invalidItem }
        try transact(context: context, now: now) { entry.item = item; entry.timestamp = at }
    }
    static func delete(_ entry: ApplianceChange, context: ModelContext, now: Date = Date()) throws {
        try transact(context: context, now: now) { context.delete(entry) }
    }
    static func count(item: SupplyItem, count: Int, threshold: Int, at: Date, kind: StockCountKind, context: ModelContext, now: Date = Date()) throws {
        guard ApplianceRules.validStock(count), ApplianceRules.validStock(threshold) else { throw ApplianceError.invalidStock }
        guard at <= now else { throw ApplianceError.invalidDate }
        let snapshot = SupplyCount(key: item.key, count: count, countedAt: at, kind: kind, recordedAt: now)
        let prefs = try context.fetch(FetchDescriptor<CarePreferences>()).first
        snapshot.revision = (prefs?.revision ?? 0) + 1
        let prospective = try context.fetch(FetchDescriptor<SupplyCount>()).map(\.snapshot) + [snapshot.snapshot]
        let changes = try context.fetch(FetchDescriptor<ApplianceChange>()).map(\.snapshot)
        try ApplianceRules.validateStock(key: item.key, counts: prospective, changes: changes)
        try transact(context: context, now: now) {
            snapshot.revision = try nextRevision(context); context.insert(snapshot); item.lowThreshold = threshold
        }
    }
    static func saveSchedule(profile: CareProfile, values: [String: Int], enabled: Bool, context: ModelContext, now: Date = Date()) throws {
        for rule in ApplianceRules.rules(for: profile.system) {
            guard let value = values[rule.id], rule.allowed.contains(value) else { throw ApplianceError.invalidInterval }
        }
        try transact(context: context, now: now) {
            try prepare(profile: profile, context: context, now: now)
            for schedule in try context.fetch(FetchDescriptor<ApplianceSchedule>()) where schedule.system == profile.system {
                schedule.intervalValue = values[schedule.key] ?? schedule.intervalValue
            }
            let prefs = try context.fetch(FetchDescriptor<CarePreferences>()).first
            prefs?.notificationsEnabled = enabled
            if !enabled {
                for schedule in try context.fetch(FetchDescriptor<ApplianceSchedule>()) { schedule.notifiedDue = nil }
                for supply in try context.fetch(FetchDescriptor<SupplyItem>()) { supply.notifiedEpisode = nil }
            }
        }
    }
    static func switchSystem(_ system: ApplianceSystem, profile: CareProfile, context: ModelContext, now: Date = Date()) throws {
        try transact(context: context, now: now) { profile.system = system; try prepare(profile: profile, context: context, now: now) }
    }
    private static func nextRevision(_ context: ModelContext) throws -> Int {
        guard let prefs = try context.fetch(FetchDescriptor<CarePreferences>()).first else { throw ApplianceError.invalidItem }
        prefs.revision += 1; return prefs.revision
    }
    static func refreshEpisodes(context: ModelContext, now: Date) throws {
        let counts = try context.fetch(FetchDescriptor<SupplyCount>())
        let changes = try context.fetch(FetchDescriptor<ApplianceChange>())
        for item in try context.fetch(FetchDescriptor<SupplyItem>()) {
            if item.stock(counts: counts, changes: changes).isLow {
                if item.lowEpisode == nil { item.lowEpisode = UUID(); item.lowSince = now; item.notifiedEpisode = nil }
            } else { item.lowEpisode = nil; item.lowSince = nil; item.notifiedEpisode = nil }
        }
    }
    private static func transact(context: ModelContext, now: Date, _ mutation: () throws -> Void) throws {
        do { try mutation(); try refreshEpisodes(context: context, now: now); try context.save() }
        catch { context.rollback(); throw error }
    }
    static func seedDemo(profile: CareProfile, context: ModelContext, now: Date = Date()) throws {
        try prepare(profile: profile, context: context, now: now)
        for rule in ApplianceRules.rules(for: profile.system) {
            let start = now.addingTimeInterval(-6 * 86_400)
            let item = try context.fetch(FetchDescriptor<SupplyItem>()).first { $0.key == rule.id }
            let count = SupplyCount(key: rule.id, count: rule.item == .pouch ? 4 : 12, countedAt: start, kind: .monthly, isSample: true)
            count.revision = try nextRevision(context); context.insert(count)
            let change = ApplianceChange(system: profile.system, item: rule.item, timestamp: now.addingTimeInterval(rule.item == .wafer ? -3 * 86_400 : -86_400), isSample: true)
            change.revision = try nextRevision(context); context.insert(change)
            if let schedule = try context.fetch(FetchDescriptor<ApplianceSchedule>()).first(where: { $0.key == rule.id }) { schedule.startedAt = start }
            item?.lowThreshold = ApplianceContent.defaultThreshold
        }
        try refreshEpisodes(context: context, now: now); try context.save()
    }
}
