import XCTest
import SwiftData
@testable import StomaSphere

final class ApplianceRuleTests: XCTestCase {
    func testRuleRangesDefaultsItemsAndReviewMetadata() {
        XCTAssertEqual(ApplianceRules.rules(for: .twoPiece).map(\.item), [.wafer, .pouch])
        XCTAssertEqual(ApplianceRules.rules(for: .onePiece).map(\.item), [.unit])
        XCTAssertEqual(ApplianceRules.rules(for: .closedEnd).map(\.item), [.pouch])
        XCTAssertEqual(ApplianceContent.rules.map(\.defaultValue), [4, 2, 2, 2])
        XCTAssertEqual(Set(ApplianceContent.rules.map(\.id)).count, 4)
        for rule in ApplianceContent.rules {
            XCTAssertTrue(rule.needsClinicianReview); XCTAssertFalse(rule.source.title.isEmpty)
            for value in rule.allowed { XCTAssertTrue(ApplianceRules.validInterval(value, system: rule.system, item: rule.item)) }
            for value in [rule.allowed.lowerBound - 1, rule.allowed.upperBound + 1] { XCTAssertFalse(ApplianceRules.validInterval(value, system: rule.system, item: rule.item)) }
        }
        XCTAssertFalse(ApplianceRules.validInterval(2, system: .onePiece, item: .wafer))
    }
    func testCalendarDaysPreserveLocalTimeAcrossDST() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 6, hour: 10)))
        let due = try ApplianceRules.due(from: start, value: 3, system: .twoPiece, item: .wafer, calendar: calendar)
        XCTAssertEqual(calendar.component(.hour, from: due), 10)
        XCTAssertEqual(due.timeIntervalSince(start), 71 * 3600)
    }
    func testClosedEndIntervalsAreEvenlySpacedElapsedHours() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        for rate in 1...3 { XCTAssertEqual(try ApplianceRules.due(from: start, value: rate, system: .closedEnd, item: .pouch).timeIntervalSince(start), 86_400 / Double(rate)) }
        XCTAssertThrowsError(try ApplianceRules.due(from: start, value: 0, system: .closedEnd, item: .pouch))
    }
    func testLedgerUnknownZeroAndThresholdBoundary() {
        let t = Date(); let key = "item"
        XCTAssertNil(ApplianceRules.stock(key: key, threshold: 3, counts: [], changes: []).count)
        XCTAssertFalse(ApplianceRules.stock(key: key, threshold: 3, counts: [], changes: []).isLow)
        for count in [0, 3, 4] {
            let s = CountSnapshot(id: UUID(), key: key, at: t, recordedAt: t, count: count)
            let result = ApplianceRules.stock(key: key, threshold: 3, counts: [s], changes: [])
            XCTAssertEqual(result.count, count); XCTAssertEqual(result.isLow, count <= 3)
        }
        XCTAssertTrue(StockStatus(count: 0, threshold: 0).isLow)
        XCTAssertFalse(ApplianceRules.validStock(-1)); XCTAssertFalse(ApplianceRules.validStock(100_001))
        XCTAssertTrue(ApplianceRules.validStock(0)); XCTAssertTrue(ApplianceRules.validStock(100_000))
    }
    func testLedgerUsesLatestSnapshotAndDeterministicSameTimeRevision() {
        let t = Date(); let key = "item"
        let old = CountSnapshot(id: UUID(), key: key, at: t.addingTimeInterval(-100), recordedAt: t, revision: 1, count: 20)
        let latest = CountSnapshot(id: UUID(), key: key, at: t, recordedAt: t, revision: 3, count: 5)
        let before = ChangeSnapshot(id: UUID(), key: key, at: t, recordedAt: t, revision: 2)
        let after = ChangeSnapshot(id: UUID(), key: key, at: t, recordedAt: t, revision: 4)
        XCTAssertEqual(ApplianceRules.stock(key: key, threshold: 1, counts: [latest, old], changes: [before, after]).count, 4)
        XCTAssertEqual(ApplianceRules.stock(key: "other", threshold: 1, counts: [latest], changes: [after]).count, nil)
        let corrected = CountSnapshot(id: UUID(), key: key, at: t, recordedAt: t, revision: 5, count: 8)
        XCTAssertEqual(ApplianceRules.stock(key: key, threshold: 1, counts: [corrected, latest], changes: [after]).count, 8)
    }
    func testLatestChangeScopesToSystemComponentAndScheduleStart() {
        let t = Date(); let key = ApplianceRules.key(.twoPiece, .pouch)
        let early = ChangeSnapshot(id: UUID(), key: key, at: t.addingTimeInterval(-1), recordedAt: t)
        let now = ChangeSnapshot(id: UUID(), key: key, at: t, recordedAt: t)
        let other = ChangeSnapshot(id: UUID(), key: ApplianceRules.key(.closedEnd, .pouch), at: t.addingTimeInterval(1), recordedAt: t)
        XCTAssertEqual(ApplianceRules.latestChange(key: key, since: t, changes: [early, other, now]), now)
        XCTAssertNil(ApplianceRules.latestChange(key: key, since: t.addingTimeInterval(2), changes: [early, now]))
    }
}

@MainActor final class ApplianceStoreTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func setupStore(system: ApplianceSystem = .twoPiece) throws -> (ModelContainer, ModelContext, CareProfile) {
        let container = try ModelContainer(for: CareSchema.schema, configurations: ModelConfiguration(schema: CareSchema.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(container); let profile = CareProfile(completed: true); profile.system = system
        context.insert(profile); try context.save(); try CareStore.bootstrap(profile: profile, context: context, now: now)
        return (container, context, profile)
    }
    private func item(_ kind: CareItem, system: ApplianceSystem = .twoPiece, context: ModelContext) throws -> SupplyItem {
        try XCTUnwrap(context.fetch(FetchDescriptor<SupplyItem>()).first { $0.key == ApplianceRules.key(system, kind) })
    }
    private func stock(_ item: SupplyItem, _ context: ModelContext) throws -> Int? { item.stock(counts: try context.fetch(FetchDescriptor<SupplyCount>()), changes: try context.fetch(FetchDescriptor<ApplianceChange>())).count }
    func testUnknownStockAllowsFactualChange() throws {
        let (_, context, _) = try setupStore()
        XCTAssertNoThrow(try CareStore.record(system: .twoPiece, item: .pouch, at: now, context: context, now: now))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ApplianceChange>()), 1)
    }
    func testOneTapConsumesExactlyOneAndKeepsDiscrepancy() throws {
        let (_, context, _) = try setupStore(); let pouch = try item(.pouch, context: context)
        try CareStore.count(item: pouch, count: 1, threshold: 0, at: now, kind: .monthly, context: context, now: now)
        _ = try CareStore.record(system: .twoPiece, item: .pouch, at: now, context: context, now: now)
        XCTAssertEqual(try stock(pouch, context), 0)
        XCTAssertNoThrow(try CareStore.record(system: .twoPiece, item: .pouch, at: now, context: context, now: now))
        XCTAssertEqual(try stock(pouch, context), -1); XCTAssertEqual(try context.fetchCount(FetchDescriptor<ApplianceChange>()), 2)
    }
    func testTwoPieceSchedulesResetIndependentlyAndDeleteRestores() throws {
        let (_, context, _) = try setupStore()
        for kind in [CareItem.pouch, .wafer] { try CareStore.count(item: item(kind, context: context), count: 5, threshold: 1, at: now, kind: .monthly, context: context, now: now) }
        let schedules = try context.fetch(FetchDescriptor<ApplianceSchedule>())
        let wafer = try XCTUnwrap(schedules.first { $0.key == ApplianceRules.key(.twoPiece, .wafer) })
        let pouch = try XCTUnwrap(schedules.first { $0.key == ApplianceRules.key(.twoPiece, .pouch) })
        let oldWafer = try wafer.nextDue([]); let oldPouch = try pouch.nextDue([])
        let change = try CareStore.record(system: .twoPiece, item: .pouch, at: now.addingTimeInterval(3600), context: context, now: now.addingTimeInterval(3600))
        let changes = try context.fetch(FetchDescriptor<ApplianceChange>())
        XCTAssertEqual(try wafer.nextDue(changes), oldWafer); XCTAssertEqual(try pouch.nextDue(changes).timeIntervalSince(oldPouch), 3600)
        try CareStore.delete(change, context: context, now: now.addingTimeInterval(3600))
        XCTAssertEqual(try stock(item(.pouch, context: context), context), 5)
        XCTAssertEqual(try pouch.nextDue(context.fetch(FetchDescriptor<ApplianceChange>())), oldPouch)
    }
    func testCorrectingItemRestoresOldSupplyAndConsumesNewSupply() throws {
        let (_, context, _) = try setupStore(); let pouch = try item(.pouch, context: context); let wafer = try item(.wafer, context: context)
        for i in [pouch, wafer] { try CareStore.count(item: i, count: 5, threshold: 1, at: now, kind: .monthly, context: context, now: now) }
        let change = try CareStore.record(system: .twoPiece, item: .pouch, at: now, context: context, now: now)
        try CareStore.edit(change, item: .wafer, at: now, context: context, now: now)
        XCTAssertEqual(try stock(pouch, context), 5); XCTAssertEqual(try stock(wafer, context), 4)
        try CareStore.count(item: pouch, count: 0, threshold: 0, at: now, kind: .adjustment, context: context, now: now)
        XCTAssertNoThrow(try CareStore.edit(change, item: .pouch, at: now.addingTimeInterval(1), context: context, now: now.addingTimeInterval(1)))
        XCTAssertEqual(change.item, .pouch); XCTAssertEqual(try stock(wafer, context), 5); XCTAssertEqual(try stock(pouch, context), -1)
    }
    func testNewerMonthlyCountRemainsAuthoritativeAfterOldEntryCorrection() throws {
        let (_, context, _) = try setupStore(); let pouch = try item(.pouch, context: context)
        try CareStore.count(item: pouch, count: 10, threshold: 2, at: now, kind: .monthly, context: context, now: now)
        let change = try CareStore.record(system: .twoPiece, item: .pouch, at: now.addingTimeInterval(1), context: context, now: now.addingTimeInterval(1))
        try CareStore.count(item: pouch, count: 3, threshold: 2, at: now.addingTimeInterval(2), kind: .monthly, context: context, now: now.addingTimeInterval(2))
        XCTAssertEqual(try stock(pouch, context), 3)
        try CareStore.edit(change, item: .pouch, at: now.addingTimeInterval(3), context: context, now: now.addingTimeInterval(3))
        XCTAssertEqual(try stock(pouch, context), 2)
        try CareStore.edit(change, item: .pouch, at: now.addingTimeInterval(1), context: context, now: now.addingTimeInterval(3))
        XCTAssertEqual(try stock(pouch, context), 3)
        try CareStore.delete(change, context: context, now: now.addingTimeInterval(3)); XCTAssertEqual(try stock(pouch, context), 3)
    }
    func testBackdatedCorrectionStillResetsDueFromCorrectedTime() throws {
        let (_, context, _) = try setupStore(); let pouch = try item(.pouch, context: context)
        try CareStore.count(item: pouch, count: 5, threshold: 1, at: now, kind: .monthly, context: context, now: now)
        let change = try CareStore.record(system: .twoPiece, item: .pouch, at: now, context: context, now: now)
        let corrected = now.addingTimeInterval(-86_400)
        try CareStore.edit(change, item: .pouch, at: corrected, context: context, now: now)
        let schedule = try XCTUnwrap(context.fetch(FetchDescriptor<ApplianceSchedule>()).first { $0.key == pouch.key })
        let history = try context.fetch(FetchDescriptor<ApplianceChange>())
        XCTAssertEqual(schedule.lastChange(history)?.at, corrected)
        XCTAssertEqual(try schedule.nextDue(history), try ApplianceRules.due(from: corrected, value: 2, system: .twoPiece, item: .pouch))
        XCTAssertEqual(try stock(pouch, context), 5) // The newer actual count is authoritative.
    }
    func testStockDoesNotResetAutomaticallyAtMonthBoundary() throws {
        let (_, context, _) = try setupStore(); let pouch = try item(.pouch, context: context)
        let monthEnd = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-31T23:59:00Z"))
        try CareStore.count(item: pouch, count: 8, threshold: 2, at: monthEnd, kind: .monthly, context: context, now: now)
        _ = try CareStore.record(system: .twoPiece, item: .pouch, at: monthEnd.addingTimeInterval(120), context: context, now: now)
        XCTAssertEqual(try stock(pouch, context), 7)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SupplyCount>()), 1)
    }
    func testInvalidCountsDatesAndIntervalsDoNotMutateStore() throws {
        let (_, context, profile) = try setupStore(); let pouch = try item(.pouch, context: context)
        for value in [-1, 100_001] { XCTAssertThrowsError(try CareStore.count(item: pouch, count: value, threshold: 1, at: now, kind: .monthly, context: context, now: now)) }
        XCTAssertThrowsError(try CareStore.count(item: pouch, count: 2, threshold: -1, at: now, kind: .monthly, context: context, now: now))
        XCTAssertThrowsError(try CareStore.count(item: pouch, count: 2, threshold: 1, at: now.addingTimeInterval(1), kind: .monthly, context: context, now: now))
        XCTAssertThrowsError(try CareStore.record(system: .onePiece, item: .wafer, at: now, context: context, now: now))
        XCTAssertThrowsError(try CareStore.record(system: .twoPiece, item: .pouch, at: now.addingTimeInterval(1), context: context, now: now))
        XCTAssertThrowsError(try CareStore.saveSchedule(profile: profile, values: [ApplianceRules.key(.twoPiece, .wafer): 6], enabled: false, context: context, now: now))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SupplyCount>()), 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CarePreferences>()).first?.notificationsEnabled, true)
    }
    func testLowEpisodesPersistUntilRestockAndRecreateAtThreshold() throws {
        let (_, context, _) = try setupStore(); let pouch = try item(.pouch, context: context)
        try CareStore.count(item: pouch, count: 3, threshold: 3, at: now, kind: .monthly, context: context, now: now)
        let first = try XCTUnwrap(pouch.lowEpisode)
        _ = try CareStore.record(system: .twoPiece, item: .pouch, at: now, context: context, now: now)
        XCTAssertEqual(pouch.lowEpisode, first)
        try CareStore.count(item: pouch, count: 10, threshold: 3, at: now, kind: .adjustment, context: context, now: now)
        XCTAssertNil(pouch.lowEpisode)
        try CareStore.count(item: pouch, count: 3, threshold: 3, at: now, kind: .adjustment, context: context, now: now)
        XCTAssertNotEqual(pouch.lowEpisode, first)
    }
    func testSwitchKeepsHistoryAndStockStartsCorrectSchedulesAndRestoresIntervals() throws {
        let (_, context, profile) = try setupStore(); let pouch = try item(.pouch, context: context)
        try CareStore.count(item: pouch, count: 5, threshold: 1, at: now, kind: .monthly, context: context, now: now)
        _ = try CareStore.record(system: .twoPiece, item: .pouch, at: now, context: context, now: now)
        try CareStore.saveSchedule(profile: profile, values: [ApplianceRules.key(.twoPiece, .wafer): 5, ApplianceRules.key(.twoPiece, .pouch): 3], enabled: true, context: context, now: now)
        for system in [ApplianceSystem.onePiece, .closedEnd, .twoPiece] {
            try CareStore.switchSystem(system, profile: profile, context: context, now: now.addingTimeInterval(100))
            let active = try context.fetch(FetchDescriptor<ApplianceSchedule>()).filter { $0.system == system }
            XCTAssertEqual(active.count, ApplianceRules.rules(for: system).count)
            XCTAssertTrue(active.allSatisfy { $0.startedAt == now.addingTimeInterval(100) })
        }
        XCTAssertEqual(try stock(pouch, context), 4); XCTAssertEqual(try context.fetchCount(FetchDescriptor<ApplianceChange>()), 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<ApplianceSchedule>()).first { $0.key == ApplianceRules.key(.twoPiece, .wafer) }?.intervalValue, 5)
    }
    func testAdditiveMigrationPreservesPhase1AndCarePersistsOnReopen() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Care.store")
        do {
            let oldSchema = Schema([CareProfile.self, IntakeEntry.self, OutputEntry.self])
            let old = try ModelContainer(for: oldSchema, configurations: ModelConfiguration(schema: oldSchema, url: url, cloudKitDatabase: .none))
            let c = ModelContext(old); c.insert(CareProfile(nickname: "Fictional", completed: true)); c.insert(IntakeEntry(kind: .food, name: "Rice", amount: 1, unit: "serving")); c.insert(OutputEntry(amountML: 125)); try c.save()
        }
        do {
            let container = try ModelContainer(for: CareSchema.schema, configurations: ModelConfiguration(schema: CareSchema.schema, url: url, cloudKitDatabase: .none)); let c = ModelContext(container)
            let p = try XCTUnwrap(c.fetch(FetchDescriptor<CareProfile>()).first)
            try CareStore.bootstrap(profile: p, context: c, now: now)
            try CareStore.count(item: item(.pouch, context: c), count: 5, threshold: 1, at: now, kind: .monthly, context: c, now: now)
            _ = try CareStore.record(system: .twoPiece, item: .pouch, at: now, context: c, now: now)
            XCTAssertEqual(try c.fetchCount(FetchDescriptor<IntakeEntry>()), 1); XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputEntry>()), 1)
        }
        let container = try ModelContainer(for: CareSchema.schema, configurations: ModelConfiguration(schema: CareSchema.schema, url: url, cloudKitDatabase: .none)); let c = ModelContext(container)
        XCTAssertEqual(try c.fetch(FetchDescriptor<CareProfile>()).first?.nickname, "Fictional")
        XCTAssertEqual(try stock(item(.pouch, context: c), c), 4)
    }
}
