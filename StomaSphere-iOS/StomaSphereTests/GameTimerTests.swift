import XCTest
import SwiftData
@testable import StomaSphere

@MainActor private final class FaultGameNotices: GameTimerNoticeClient {
    var permitted = true, failPermission = false, failAdd = false
    var ids = Set<String>(), added: [String] = [], cancelled = Set<String>()
    var onAdd: (() throws -> Void)?
    func allowed(request: Bool) async throws -> Bool { if failPermission { throw RewardError.storage }; return permitted }
    func identifiers() async -> Set<String> { ids }
    func cancel(_ ids: Set<String>) { self.ids.subtract(ids); cancelled.formUnion(ids) }
    func add(id: String, end: Date, now: Date) async throws { if failAdd { throw RewardError.storage }; try onAdd?(); added.append(id); ids.insert(id) }
}
@MainActor final class GameTimerTests: XCTestCase {
    private func fixture() throws -> (ModelContext, CareProfile, RewardStore) {
        let schema = CareSchema.schema, gate = ParentGate(vault: MemoryParentPINVault()); try gate.setup("123456", confirmation: "123456")
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)); let c = ModelContext(container); c.autosaveEnabled = false
        let p = CareProfile(completed: true); c.insert(p); try c.save(); let store = RewardStore(gate: gate)
        try store.setEnabled(true, profile: p.id, context: c, now: ReportFixture.now); try store.startTimer(profile: p.id, minutes: 1, context: c, now: ReportFixture.now)
        return (c, p, store)
    }
    func testScheduleDeduplicatesAndCancelsOnlyItsOwnStaleNamespace() async throws {
        let (c, p, store) = try fixture(); let client = FaultGameNotices(); client.ids = ["stomasphere.game.old", "stomasphere.care.keep"]
        let coordinator = GameTimerNotifications(client: client)
        await coordinator.refresh(profile: p.id, context: c, now: ReportFixture.now); await coordinator.refresh(profile: p.id, context: c, now: ReportFixture.now)
        XCTAssertEqual(client.added.count, 1); XCTAssertTrue(client.ids.contains("stomasphere.care.keep")); XCTAssertFalse(client.ids.contains("stomasphere.game.old"))
        try store.stopTimer(profile: p.id, context: c); await coordinator.refresh(profile: p.id, context: c, now: ReportFixture.now)
        XCTAssertEqual(client.ids, ["stomasphere.care.keep"])
    }
    func testExpiryDoesNotRestartOrScheduleLateNotification() async throws {
        let (c, p, store) = try fixture(); let client = FaultGameNotices(), coordinator = GameTimerNotifications(client: client)
        await coordinator.refresh(profile: p.id, context: c, now: ReportFixture.now.addingTimeInterval(60))
        XCTAssertTrue(client.added.isEmpty); XCTAssertEqual(try store.settings(p.id, context: c)?.timerEnd, ReportFixture.now.addingTimeInterval(60))
    }
    func testDeniedOrFailedPermissionCancelsStaleAlertsButKeepsTimer() async throws {
        for failure in [false, true] {
            let (c, p, store) = try fixture(); let client = FaultGameNotices(); client.permitted = false; client.failPermission = failure; client.ids = ["stomasphere.game.old"]
            let coordinator = GameTimerNotifications(client: client); await coordinator.refresh(profile: p.id, context: c, request: true, now: ReportFixture.now)
            XCTAssertTrue(client.ids.isEmpty); XCTAssertNotNil(coordinator.message); XCTAssertNotNil(try store.settings(p.id, context: c)?.timerEnd)
        }
    }
    func testAddFailureRetriesWithoutChangingDeadline() async throws {
        let (c, p, store) = try fixture(); let client = FaultGameNotices(), coordinator = GameTimerNotifications(client: client); client.failAdd = true
        await coordinator.refresh(profile: p.id, context: c, now: ReportFixture.now); XCTAssertNotNil(coordinator.message)
        client.failAdd = false; await coordinator.refresh(profile: p.id, context: c, now: ReportFixture.now)
        XCTAssertEqual(client.added.count, 1); XCTAssertNil(coordinator.message); XCTAssertEqual(try store.settings(p.id, context: c)?.timerEnd, ReportFixture.now.addingTimeInterval(60))
    }
    func testStoppingDuringAwaitedAddCancelsLateAlert() async throws {
        let (c, p, store) = try fixture(); let client = FaultGameNotices(); client.onAdd = { try store.stopTimer(profile: p.id, context: c) }
        let coordinator = GameTimerNotifications(client: client); await coordinator.refresh(profile: p.id, context: c, now: ReportFixture.now)
        XCTAssertTrue(client.ids.isEmpty); XCTAssertNil(try store.settings(p.id, context: c)?.timerID)
    }
}

@MainActor final class RewardMigrationTests: XCTestCase {
    func testPhase5DiskStoreMigratesAndRewardLedgerTimerPersistWithoutChangingCare() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("Care.store"); var profileID = UUID()
        do {
            let schema = Schema([CareProfile.self, IntakeEntry.self, OutputEntry.self, CarePreferences.self, ApplianceSchedule.self, ApplianceChange.self, SupplyItem.self, SupplyCount.self, PhotoEntry.self, AIConsent.self, GuidanceRecord.self])
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)), c = ModelContext(container)
            let p = CareProfile(nickname: "Fictional migration", completed: true); p.reminderMinutes = [410, 911]; profileID = p.id; c.insert(p)
            c.insert(OutputEntry(amountML: 10, timestamp: ReportFixture.now)); c.insert(AIConsent(mode: .offline, configurationID: UUID(), model: "offline"))
            c.insert(try GuidanceRecord(photoID: UUID(), mode: .offline, model: "offline", example: true, outcome: GuidanceOutcome(disposition: .carePlan, reason: .model)))
            try c.save(); try CareStore.bootstrap(profile: p, context: c)
        }
        do {
            let schema = CareSchema.schema, gate = ParentGate(vault: MemoryParentPINVault()); try gate.setup("123456", confirmation: "123456")
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)), c = ModelContext(container), store = RewardStore(gate: gate)
            try store.setEnabled(true, profile: profileID, context: c, now: ReportFixture.now)
            c.insert(IntakeEntry(kind: .food, name: "Rice", amount: 1, unit: "serving", timestamp: ReportFixture.now)); try c.save(); try store.sync(profileID, context: c, now: ReportFixture.now)
            try store.prize(profile: profileID, name: "Story", cost: 1, context: c); try store.startTimer(profile: profileID, minutes: 10, context: c, now: ReportFixture.now)
        }
        let schema = CareSchema.schema, container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)), c = ModelContext(container)
        let p = try XCTUnwrap(c.fetch(FetchDescriptor<CareProfile>()).first)
        XCTAssertEqual(p.reminderMinutes, [410, 911]); XCTAssertEqual(p.nickname, "Fictional migration"); XCTAssertEqual(try c.fetchCount(FetchDescriptor<ApplianceSchedule>()), 4)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<AIConsent>()), 1); XCTAssertEqual(try c.fetchCount(FetchDescriptor<GuidanceRecord>()), 1); XCTAssertEqual(try c.fetch(FetchDescriptor<OutputEntry>()).first?.amountML, 10)
        XCTAssertEqual(try c.fetch(FetchDescriptor<RewardEvent>()).first?.delta, 1); XCTAssertEqual(try c.fetch(FetchDescriptor<RewardPrize>()).first?.name, "Story")
        XCTAssertEqual(try c.fetch(FetchDescriptor<RewardSettings>()).first?.timerEnd, ReportFixture.now.addingTimeInterval(600))
    }
}
