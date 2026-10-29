import XCTest
import SwiftData
@testable import StomaSphere

final class CareNoticePlannerTests: XCTestCase {
    func testDiffPreservesPhase1AndCancelsStaleCareRequests() {
        let n = CareNotice(id: CareNotificationPlanner.prefix + "new", key: "key", kind: .change, due: Date(), alreadyScheduled: false)
        let stale = CareNotificationPlanner.prefix + "old"
        let diff = CareNotificationPlanner.diff(desired: [n], pending: [stale, "stomasphere.log.540"], delivered: [stale, "stomasphere.log.780"], allowed: true)
        XCTAssertEqual(diff.cancelPending, [stale]); XCTAssertEqual(diff.removeDelivered, [stale]); XCTAssertEqual(diff.add, [n])
    }
    func testDedupePendingDeliveredAndPersistedAcknowledgements() {
        let d = Date(); let prefix = CareNotificationPlanner.prefix
        let candidates = [CareNotice(id: prefix + "a", key: "a", kind: .change, due: d, alreadyScheduled: false), CareNotice(id: prefix + "b", key: "b", kind: .reorder, due: d, alreadyScheduled: false), CareNotice(id: prefix + "c", key: "c", kind: .change, due: d, alreadyScheduled: true)]
        XCTAssertTrue(CareNotificationPlanner.diff(desired: candidates, pending: [prefix + "a"], delivered: [prefix + "b"], allowed: true).add.isEmpty)
        let denied = CareNotificationPlanner.diff(desired: candidates, pending: [prefix + "a", "stomasphere.log.540"], delivered: [], allowed: false)
        XCTAssertEqual(denied.cancelPending, [prefix + "a"]); XCTAssertTrue(denied.add.isEmpty)
    }
    func testOverdueCatchUpAndStableIdentifiers() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(CareNotificationPlanner.deliveryDate(due: now.addingTimeInterval(-1), now: now), now.addingTimeInterval(60))
        XCTAssertEqual(CareNotificationPlanner.deliveryDate(due: now.addingTimeInterval(3600), now: now), now.addingTimeInterval(3600))
        XCTAssertNotEqual(CareNotificationPlanner.changeID(key: "pouch", due: now), CareNotificationPlanner.changeID(key: "pouch", due: now.addingTimeInterval(1)))
        XCTAssertNotEqual(CareNotificationPlanner.reorderID(key: "pouch", episode: UUID()), CareNotificationPlanner.reorderID(key: "pouch", episode: UUID()))
    }
}
@MainActor private final class FakeCareNotifications: CareNotificationClient {
    var allowed = true
    var authorizationError = false
    var failNextAdd = false
    var failAtAttempt: Int?
    var attempts = 0
    var pendingIDs = Set<String>()
    var deliveredIDs = Set<String>()
    var added: [CareNotice] = []
    var cancelled = Set<String>()
    var removed = Set<String>()
    var permissionRequests = 0
    func authorized(requestPermission: Bool) async throws -> Bool { if requestPermission { permissionRequests += 1 }; if authorizationError { throw URLError(.unknown) }; return allowed }
    func pending() async -> Set<String> { pendingIDs }
    func delivered() async -> Set<String> { deliveredIDs }
    func cancelPending(_ ids: Set<String>) { cancelled.formUnion(ids); pendingIDs.subtract(ids) }
    func removeDelivered(_ ids: Set<String>) { removed.formUnion(ids); deliveredIDs.subtract(ids) }
    func add(_ notice: CareNotice, at: Date) async throws { attempts += 1; if failAtAttempt == attempts { throw URLError(.unknown) }; if failNextAdd { failNextAdd = false; throw URLError(.unknown) }; added.append(notice); pendingIDs.insert(notice.id) }
}
@MainActor final class CareCoordinatorTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func fixture() throws -> (ModelContext, CareProfile, FakeCareNotifications, CareNotificationCoordinator) {
        let schema = CareSchema.schema
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let c = ModelContext(container); let p = CareProfile(completed: true); c.insert(p); try c.save()
        try CareStore.bootstrap(profile: p, context: c, now: now)
        let client = FakeCareNotifications(); return (c, p, client, CareNotificationCoordinator(client: client))
    }
    private func supply(_ c: ModelContext, _ kind: CareItem = .pouch) throws -> SupplyItem { try XCTUnwrap(c.fetch(FetchDescriptor<SupplyItem>()).first { $0.key == ApplianceRules.key(.twoPiece, kind) }) }
    func testFirstSyncSchedulesSeparateComponentsAndDoesNotDuplicateAfterDelivery() async throws {
        let (c, p, client, coordinator) = try fixture()
        await coordinator.refresh(profile: p, context: c, now: now)
        XCTAssertEqual(client.added.count, 2)
        client.deliveredIDs = client.pendingIDs; client.pendingIDs = []
        await coordinator.refresh(profile: p, context: c, now: now.addingTimeInterval(1))
        XCTAssertEqual(client.added.count, 2)
        client.deliveredIDs = [] // A user dismissing a delivered alert must not recreate it.
        await coordinator.refresh(profile: p, context: c, now: now.addingTimeInterval(2))
        XCTAssertEqual(client.added.count, 2)
    }
    func testLoggingAndDeletingResetOnlyMatchingReminder() async throws {
        let (c, p, client, coordinator) = try fixture()
        try CareStore.count(item: supply(c), count: 10, threshold: 1, at: now, kind: .monthly, context: c, now: now)
        client.pendingIDs.insert("stomasphere.log.540")
        await coordinator.refresh(profile: p, context: c, now: now)
        let firstPouch = try XCTUnwrap(client.added.first { $0.key == ApplianceRules.key(.twoPiece, .pouch) })
        let wafer = try XCTUnwrap(client.added.first { $0.key == ApplianceRules.key(.twoPiece, .wafer) })
        let change = try CareStore.record(system: .twoPiece, item: .pouch, at: now.addingTimeInterval(10), context: c, now: now.addingTimeInterval(10))
        await coordinator.refresh(profile: p, context: c, now: now.addingTimeInterval(10))
        XCTAssertTrue(client.cancelled.contains(firstPouch.id)); XCTAssertTrue(client.pendingIDs.contains(wafer.id)); XCTAssertTrue(client.pendingIDs.contains("stomasphere.log.540"))
        XCTAssertEqual(client.added.count, 3)
        try CareStore.delete(change, context: c, now: now.addingTimeInterval(11))
        await coordinator.refresh(profile: p, context: c, now: now.addingTimeInterval(11))
        XCTAssertTrue(client.pendingIDs.contains(firstPouch.id)); XCTAssertEqual(client.added.count, 4)
    }
    func testSystemSwitchCancelsInactiveChangesAndReorderAlerts() async throws {
        let (c, p, client, coordinator) = try fixture()
        try CareStore.count(item: supply(c), count: 2, threshold: 3, at: now, kind: .monthly, context: c, now: now)
        await coordinator.refresh(profile: p, context: c, now: now)
        let old = client.pendingIDs
        try CareStore.switchSystem(.onePiece, profile: p, context: c, now: now.addingTimeInterval(1))
        await coordinator.refresh(profile: p, context: c, now: now.addingTimeInterval(1))
        XCTAssertTrue(old.isSubset(of: client.cancelled)); XCTAssertEqual(client.pendingIDs.count, 1)
        XCTAssertEqual(client.added.last?.key, ApplianceRules.key(.onePiece, .unit))
    }
    func testLowStockEpisodeSchedulesOnceRestockCancelsAndLaterLowSchedulesAgain() async throws {
        let (c, p, client, coordinator) = try fixture(); let item = try supply(c)
        try CareStore.count(item: item, count: 3, threshold: 3, at: now, kind: .monthly, context: c, now: now)
        await coordinator.refresh(profile: p, context: c, now: now)
        let first = try XCTUnwrap(client.added.first { $0.kind == .reorder })
        await coordinator.refresh(profile: p, context: c, now: now.addingTimeInterval(1))
        XCTAssertEqual(client.added.filter { $0.kind == .reorder }.count, 1)
        try CareStore.count(item: item, count: 10, threshold: 3, at: now, kind: .adjustment, context: c, now: now)
        client.deliveredIDs.insert(first.id)
        await coordinator.refresh(profile: p, context: c, now: now)
        XCTAssertTrue(client.cancelled.contains(first.id)); XCTAssertTrue(client.removed.contains(first.id))
        try CareStore.count(item: item, count: 3, threshold: 3, at: now, kind: .adjustment, context: c, now: now)
        await coordinator.refresh(profile: p, context: c, now: now)
        XCTAssertEqual(client.added.filter { $0.kind == .reorder }.count, 2); XCTAssertNotEqual(first.id, client.added.last?.id)
    }
    func testPermissionDenialCancelsCareKeepsLoggingAndCanRecover() async throws {
        let (c, p, client, coordinator) = try fixture()
        await coordinator.refresh(profile: p, context: c, now: now)
        let stale = client.pendingIDs; client.pendingIDs.insert("stomasphere.log.540"); client.allowed = false
        await coordinator.refresh(profile: p, context: c, requestPermission: true, now: now)
        XCTAssertTrue(stale.isSubset(of: client.cancelled)); XCTAssertEqual(client.pendingIDs, ["stomasphere.log.540"])
        XCTAssertTrue(coordinator.message?.contains("permission") ?? false)
        client.allowed = true
        await coordinator.refresh(profile: p, context: c, now: now)
        XCTAssertEqual(client.pendingIDs.count, 3)
    }
    func testDisablingCancelsCareAndEnablingRebuilds() async throws {
        let (c, p, client, coordinator) = try fixture()
        await coordinator.refresh(profile: p, context: c, now: now)
        let values = Dictionary(uniqueKeysWithValues: ApplianceRules.rules(for: p.system).map { ($0.id, $0.defaultValue) })
        try CareStore.saveSchedule(profile: p, values: values, enabled: false, context: c, now: now)
        await coordinator.refresh(profile: p, context: c, now: now); XCTAssertTrue(client.pendingIDs.isEmpty)
        try CareStore.saveSchedule(profile: p, values: values, enabled: true, context: c, now: now)
        await coordinator.refresh(profile: p, context: c, now: now); XCTAssertEqual(client.pendingIDs.count, 2)
    }
    func testSimulationQueuesAreIndependentOfEachOther() async throws {
        let first = SimulatedCareNotificationClient(), second = SimulatedCareNotificationClient()
        let notice = CareNotice(id: CareNotificationPlanner.prefix + "test", key: "key", kind: .change, due: now, alreadyScheduled: false)
        try await first.add(notice, at: now)
        let a = await first.pending(), b = await second.pending()
        XCTAssertEqual(a, [notice.id]); XCTAssertTrue(b.isEmpty)
        first.cancelPending([notice.id]); let cleared = await first.pending(); XCTAssertTrue(cleared.isEmpty)
    }
    func testConcurrentRefreshesDoNotDoubleQueue() async throws {
        let (c, p, client, coordinator) = try fixture()
        async let first: Void = coordinator.refresh(profile: p, context: c, now: now)
        async let second: Void = coordinator.refresh(profile: p, context: c, now: now)
        _ = await (first, second)
        XCTAssertEqual(client.added.count, 2)
    }
    func testAddFailureKeepsSavedStockAndRetriesMissingRequests() async throws {
        let (c, p, client, coordinator) = try fixture()
        try CareStore.count(item: supply(c), count: 2, threshold: 3, at: now, kind: .monthly, context: c, now: now)
        client.failNextAdd = true
        await coordinator.refresh(profile: p, context: c, now: now)
        XCTAssertTrue(coordinator.message?.contains("could not") ?? false)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<SupplyCount>()), 1)
        await coordinator.refresh(profile: p, context: c, now: now)
        XCTAssertEqual(client.pendingIDs.count, 3)
    }
    func testPartialSchedulingFailureRetriesOnlyMissingCandidates() async throws {
        let (c, p, client, coordinator) = try fixture()
        client.failAtAttempt = 2
        await coordinator.refresh(profile: p, context: c, now: now)
        XCTAssertEqual(client.pendingIDs.count, 1)
        await coordinator.refresh(profile: p, context: c, now: now)
        XCTAssertEqual(client.pendingIDs.count, 2); XCTAssertEqual(client.added.count, 2)
    }
    func testAuthorizationFailureStillCancelsStaleSystemRequests() async throws {
        let (c, p, client, coordinator) = try fixture()
        await coordinator.refresh(profile: p, context: c, now: now)
        let old = client.pendingIDs; client.authorizationError = true
        try CareStore.switchSystem(.onePiece, profile: p, context: c, now: now)
        await coordinator.refresh(profile: p, context: c, now: now)
        XCTAssertTrue(old.isSubset(of: client.cancelled))
    }
}
