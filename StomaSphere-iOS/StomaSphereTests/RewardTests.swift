import XCTest
import SwiftData
import Security
@testable import StomaSphere

final class RewardRuleTests: XCTestCase {
    private let now = ReportFixture.now
    private func log(_ kind: String = "Food", at: Date? = nil, sample: Bool = false, id: UUID = UUID()) -> RewardLog { .init(id: id, kind: kind, at: at ?? now, sample: sample) }
    func testCreditsCapEachKindPerDayWithoutUsingAmountsSymptomsOrPhotos() {
        let logs = [log(), log(), log("Fluid"), log("Output"), log("Photo"), log("Wafer")]
        let result = RewardRules.credits(profile: UUID(), logs: logs, excluded: [], usedSources: [], usedKeys: [], enabledAt: now.addingTimeInterval(-10), now: now)
        XCTAssertEqual(result.count, 3); XCTAssertEqual(Set(result.map(\.kind)), Set(["Food", "Fluid", "Output"]))
        XCTAssertFalse(RewardContent.earningNote.isEmpty); XCTAssertTrue(RewardContent.source.review.contains("review"))
    }
    func testCreditsRespectBaselineUsedIDsSlotsSamplesFutureAndEnableTime() {
        let profile = UUID(), id = UUID()
        let candidate = log(id: id)
        let arguments = [candidate, log("Fluid", sample: true), log("Output", at: now.addingTimeInterval(1)), log("Food", at: now.addingTimeInterval(-20))]
        let first = RewardRules.credits(profile: profile, logs: arguments, excluded: [], usedSources: [], usedKeys: [], enabledAt: now.addingTimeInterval(-10), now: now)
        XCTAssertEqual(first.count, 1)
        for (excluded, used, keys) in [(Set([id]), Set<UUID>(), Set<String>()), (Set<UUID>(), Set([id]), Set<String>()), (Set<UUID>(), Set<UUID>(), Set(first.map(\.key)))] {
            XCTAssertTrue(RewardRules.credits(profile: profile, logs: [candidate], excluded: excluded, usedSources: used, usedKeys: keys, enabledAt: now, now: now).isEmpty)
        }
        XCTAssertEqual(RewardRules.credits(profile: profile, logs: [log(sample: true)], excluded: [], usedSources: [], usedKeys: [], enabledAt: now, now: now, samples: true).count, 1)
    }
    func testDelayedCollectionCoversEachDayAndDSTStillHasThreeSlots() {
        let calendar = ReportFixture.calendar, end = ISO8601DateFormatter().date(from: "2026-11-02T18:00:00Z")!
        let first = ISO8601DateFormatter().date(from: "2026-11-01T06:30:00Z")!, second = first.addingTimeInterval(3600)
        let logs = [log(at: first), log(at: second), log("Fluid", at: second), log("Output", at: second), log(at: end)]
        let result = RewardRules.credits(profile: UUID(), logs: logs, excluded: [], usedSources: [], usedKeys: [], enabledAt: first, now: end, calendar: calendar)
        XCTAssertEqual(result.count, 4); XCTAssertEqual(RewardRules.dayKey(first, calendar: calendar), RewardRules.dayKey(second, calendar: calendar))
    }
    func testSameSourceCannotEarnTwiceEvenIfDateOrKindChanges() {
        let id = UUID(), profile = UUID()
        let result = RewardRules.credits(profile: profile, logs: [log(id: id), log("Fluid", id: id)], excluded: [], usedSources: [], usedKeys: [], enabledAt: now, now: now)
        XCTAssertEqual(result.count, 1)
        XCTAssertTrue(RewardRules.credits(profile: profile, logs: [log("Output", id: id)], excluded: [], usedSources: [id], usedKeys: [], enabledAt: now, now: now).isEmpty)
    }
    func testInvalidClockCannotGenerateCredits() {
        let invalid = Date(timeIntervalSince1970: .nan)
        XCTAssertTrue(RewardRules.credits(profile: UUID(), logs: [log()], excluded: [], usedSources: [], usedKeys: [], enabledAt: invalid, now: now).isEmpty)
        XCTAssertTrue(RewardRules.credits(profile: UUID(), logs: [log()], excluded: [], usedSources: [], usedKeys: [], enabledAt: now, now: invalid).isEmpty)
    }
    func testBalanceRejectsInvalidOrNegativeHistoryAndKeepsAppendOrder() throws {
        XCTAssertEqual(try RewardRules.balance([1, 1, -2, 1]), 1)
        for value in [[0], [2], [-1], [1, -2], [Int.max], [1, -1001]] { XCTAssertThrowsError(try RewardRules.balance(value)) }
    }
    func testPrizeAndTimerBoundsAndDeadlineSurviveWallClockAdvance() throws {
        XCTAssertTrue(RewardRules.validPrize(name: " Story ", cost: 1)); XCTAssertTrue(RewardRules.validPrize(name: "Game", cost: 1000))
        for (name, cost) in [("", 1), ("\n", 1), ("New\nline", 1), (String(repeating: "a", count: 61), 5), ("Story", 0), ("Story", 1001)] { XCTAssertFalse(RewardRules.validPrize(name: name, cost: cost)) }
        for minutes in [0, 61, -1] { XCTAssertThrowsError(try RewardRules.deadline(minutes: minutes, now: now)) }
        let end = try RewardRules.deadline(minutes: 1, now: now)
        XCTAssertEqual(end.timeIntervalSince(now), 60); XCTAssertEqual(RewardRules.remaining(start: now, end: end, now: now.addingTimeInterval(0.5)), 60)
        XCTAssertEqual(RewardRules.remaining(start: now, end: end, now: end), 0); XCTAssertEqual(RewardRules.remaining(start: now, end: end, now: now.addingTimeInterval(-1)), 0)
        XCTAssertEqual(RewardRules.remaining(start: nil, end: nil, now: now), 0)
        XCTAssertEqual(try RewardRules.deadline(minutes: 60, now: now).timeIntervalSince(now), 3600)
    }
    func testGuideHasDistinctOrderedReviewedStepsAndClosedEndIsNotConstruction() {
        for system in PouchGuideSystem.allCases {
            let steps = PouchGuideContent.steps(system)
            XCTAssertEqual(steps.count, 6); XCTAssertEqual(Set(steps.map(\.id)).count, 6)
            XCTAssertTrue(steps.allSatisfy { !$0.title.isEmpty && !$0.text.isEmpty && !$0.symbol.isEmpty && $0.needsClinicianReview && $0.sources.allSatisfy { $0.url != nil && !$0.review.isEmpty } })
        }
        XCTAssertNotEqual(PouchGuideContent.steps(.twoPiece)[4].text, PouchGuideContent.steps(.onePiece)[4].text)
        XCTAssertNil(PouchGuideContent.initial(.closedEnd)); XCTAssertEqual(PouchGuideContent.initial(.onePiece), .onePiece)
    }
}

private final class FaultPINVault: ParentPINVault {
    var record: ParentPINRecord?
    var failRead = false, failWrite = false
    @MainActor func read() throws -> ParentPINRecord? { if failRead { throw RewardError.secureStorage }; return record }
    @MainActor func write(_ record: ParentPINRecord) throws { if failWrite { throw RewardError.secureStorage }; self.record = record }
}
@MainActor final class ParentGateTests: XCTestCase {
    func testPBKDFKnownVectorSaltAndConstantLengthVerification() throws {
        let result = try ParentPINHasher.derive("123456", salt: Data(repeating: 0, count: 16))
        XCTAssertEqual(result.map { String(format: "%02x", $0) }.joined(), "9dc8042b129d63e74ca99c0b853089ea15cbc3da8bf4046c5e2cb8960cf4b93a")
        let a = try ParentPINHasher.create("123456"), b = try ParentPINHasher.create("123456")
        XCTAssertNotEqual(a.salt, b.salt); XCTAssertNotEqual(a.digest, b.digest)
        XCTAssertTrue(try ParentPINHasher.matches("123456", record: a)); XCTAssertFalse(try ParentPINHasher.matches("654321", record: a))
        XCTAssertNil(try JSONEncoder().encode(a).range(of: Data("123456".utf8)))
    }
    func testPINSyntaxAndMalformedRecordsAreRejected() throws {
        for pin in ["", "12345", "1234567", "１２３４５６", "12345a", "123 56"] { XCTAssertFalse(ParentPINHasher.valid(pin)); XCTAssertThrowsError(try ParentPINHasher.create(pin)) }
        for record in [ParentPINRecord(salt: Data(), digest: Data(repeating: 0, count: 32), rounds: 100000), ParentPINRecord(salt: Data(repeating: 0, count: 16), digest: Data(), rounds: 100000), ParentPINRecord(salt: Data(repeating: 0, count: 16), digest: Data(repeating: 0, count: 32), rounds: 1)] { XCTAssertThrowsError(try ParentPINHasher.matches("123456", record: record)) }
    }
    func testSetupConfirmationExistingPINAndSessionExpiry() throws {
        let vault = MemoryParentPINVault(); var uptime = 10.0; let gate = ParentGate(vault: vault, uptime: { uptime })
        XCTAssertFalse(try gate.configured()); XCTAssertThrowsError(try gate.setup("123456", confirmation: "123455")); XCTAssertNil(vault.record)
        try gate.setup("123456", confirmation: "123456"); XCTAssertTrue(gate.unlocked)
        XCTAssertThrowsError(try gate.setup("654321", confirmation: "654321")); XCTAssertFalse(gate.unlocked)
        try gate.unlock("123456"); uptime += 300; XCTAssertFalse(gate.unlocked); XCTAssertThrowsError(try gate.require())
    }
    func testFiveFailuresPersistCooldownAcrossGateInstancesAndExpire() throws {
        let vault = MemoryParentPINVault(); let gate = ParentGate(vault: vault); try gate.setup("123456", confirmation: "123456")
        let now = ReportFixture.now
        for _ in 0..<5 { XCTAssertThrowsError(try gate.unlock("000000", now: now)) }
        XCTAssertFalse(gate.unlocked); XCTAssertEqual(vault.record?.blockedUntil, now.addingTimeInterval(300))
        let reopened = ParentGate(vault: vault); XCTAssertThrowsError(try reopened.unlock("123456", now: now.addingTimeInterval(299)))
        try reopened.unlock("123456", now: now.addingTimeInterval(300)); XCTAssertTrue(reopened.unlocked); XCTAssertNil(vault.record?.blockedUntil); XCTAssertEqual(vault.record?.failures, 0)
    }
    func testSecureReadWriteFailureNeverUnlocksEvenWithCorrectPIN() throws {
        let vault = FaultPINVault(), gate: ParentGate
        gate = ParentGate(vault: vault); vault.failWrite = true
        XCTAssertThrowsError(try gate.setup("123456", confirmation: "123456")); XCTAssertFalse(gate.unlocked)
        vault.failWrite = false; try gate.setup("123456", confirmation: "123456"); gate.lock(); vault.failWrite = true
        XCTAssertThrowsError(try gate.unlock("123456")); XCTAssertFalse(gate.unlocked)
        vault.failWrite = false; vault.failRead = true; XCTAssertThrowsError(try gate.unlock("123456")); XCTAssertFalse(gate.unlocked)
    }
    func testChangePINRequiresSessionAndLocksAfterSuccessOrSecureFailure() throws {
        let vault = FaultPINVault(); let gate = ParentGate(vault: vault)
        XCTAssertThrowsError(try gate.change("123456", confirmation: "123456"))
        try gate.setup("123456", confirmation: "123456"); try gate.change("654321", confirmation: "654321"); XCTAssertFalse(gate.unlocked)
        XCTAssertThrowsError(try gate.unlock("123456")); try gate.unlock("654321")
        vault.failWrite = true; XCTAssertThrowsError(try gate.change("111111", confirmation: "111111")); XCTAssertFalse(gate.unlocked)
    }
    func testRealIsolatedKeychainRoundTripUsesDeviceOnlyProtection() throws {
        let service = "edu.stomasphere.test.parent." + UUID().uuidString
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        defer { SecItemDelete(q as CFDictionary) }
        let vault = KeychainParentPINVault(service: service); XCTAssertNil(try vault.read())
        let record = try ParentPINHasher.create("123456"); try vault.write(record)
        XCTAssertEqual(try KeychainParentPINVault(service: service).read(), record)
        var query = q; query[kSecReturnAttributes as String] = true; var result: CFTypeRef?
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &result), errSecSuccess)
        XCTAssertEqual((result as? [String: Any])?[kSecAttrAccessible as String] as? String, kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
    }
}

@MainActor final class RewardStoreTests: XCTestCase {
    private func fixture(save: @escaping (ModelContext) throws -> Void = { try $0.save() }) throws -> (ModelContext, CareProfile, ParentGate, RewardStore) {
        let schema = CareSchema.schema; let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let c = ModelContext(container); c.autosaveEnabled = false; let p = CareProfile(completed: true); c.insert(p); try c.save()
        let gate = ParentGate(vault: MemoryParentPINVault()); try gate.setup("123456", confirmation: "123456")
        return (c, p, gate, RewardStore(gate: gate, save: save))
    }
    private func add(_ c: ModelContext, at: Date, sample: Bool = false) throws {
        c.insert(IntakeEntry(kind: .food, name: "Rice", amount: 1, unit: "serving", timestamp: at, isSample: sample)); c.insert(IntakeEntry(kind: .fluid, name: "Water", amount: 100, unit: "mL", timestamp: at, isSample: sample)); c.insert(OutputEntry(amountML: 0, timestamp: at, isSample: sample)); try c.save()
    }
    func testOptInExcludesExistingLogsAndNewCheckInsEarnOnlyOnce() throws {
        let (c, p, _, store) = try fixture(); let now = ReportFixture.now
        try add(c, at: now); XCTAssertEqual(try store.sync(p.id, context: c, now: now), 0)
        try store.setEnabled(true, profile: p.id, context: c, now: now)
        try add(c, at: now.addingTimeInterval(1)); try add(c, at: now.addingTimeInterval(2))
        XCTAssertEqual(try store.sync(p.id, context: c, now: now.addingTimeInterval(3)), 3)
        XCTAssertEqual(try store.sync(p.id, context: c, now: now.addingTimeInterval(4)), 0); XCTAssertEqual(try store.balance(p.id, context: c), 3)
        let source = try XCTUnwrap(c.fetch(FetchDescriptor<IntakeEntry>()).first); source.timestamp = now.addingTimeInterval(86400); try c.save()
        XCTAssertEqual(try store.sync(p.id, context: c, now: now.addingTimeInterval(86401)), 0)
    }
    func testNormalSamplesFutureAndPreEnableBackdatesDoNotEarn() throws {
        let (c, p, _, store) = try fixture(); let now = ReportFixture.now
        try store.setEnabled(true, profile: p.id, context: c, now: now)
        try add(c, at: now, sample: true); try add(c, at: now.addingTimeInterval(-1)); try add(c, at: now.addingTimeInterval(60))
        XCTAssertEqual(try store.sync(p.id, context: c, now: now), 0)
        XCTAssertEqual(try store.sync(p.id, context: c, now: now.addingTimeInterval(60)), 3)
    }
    func testCorrectionsAndDeletionDoNotTakeTokensOrChangeCareData() throws {
        let (c, p, _, store) = try fixture(); let now = ReportFixture.now
        try store.setEnabled(true, profile: p.id, context: c, now: now); try add(c, at: now); try store.sync(p.id, context: c, now: now)
        let output = try XCTUnwrap(c.fetch(FetchDescriptor<OutputEntry>()).first); output.amountML = 99; try c.save(); c.delete(output); try c.save()
        try store.sync(p.id, context: c, now: now); XCTAssertEqual(try store.balance(p.id, context: c), 3); XCTAssertEqual(try c.fetchCount(FetchDescriptor<IntakeEntry>()), 2)
    }
    func testPauseReenableKeepsBalanceAndExcludesDisabledPeriodAndStopsTimer() throws {
        let (c, p, _, store) = try fixture(); let now = ReportFixture.now
        try store.setEnabled(true, profile: p.id, context: c, now: now); try add(c, at: now); try store.sync(p.id, context: c, now: now)
        try store.startTimer(profile: p.id, minutes: 10, context: c, now: now); try store.setEnabled(false, profile: p.id, context: c, now: now)
        XCTAssertNil(try store.settings(p.id, context: c)?.timerID); try add(c, at: now.addingTimeInterval(86400))
        XCTAssertEqual(try store.sync(p.id, context: c, now: now.addingTimeInterval(86400)), 0)
        try store.setEnabled(true, profile: p.id, context: c, now: now.addingTimeInterval(86401)); try store.sync(p.id, context: c, now: now.addingTimeInterval(86402))
        XCTAssertEqual(try store.balance(p.id, context: c), 3)
    }
    func testPrizeRedemptionIsAtomicNonnegativeAndKeepsHistoricalTitleAfterEditArchive() throws {
        let (c, p, _, store) = try fixture(); let now = ReportFixture.now
        try store.setEnabled(true, profile: p.id, context: c, now: now); try add(c, at: now); try store.sync(p.id, context: c, now: now)
        try store.prize(profile: p.id, name: "Story", cost: 2, context: c)
        let prize = try XCTUnwrap(c.fetch(FetchDescriptor<RewardPrize>()).first)
        try store.redeem(prize, context: c); XCTAssertEqual(try store.balance(p.id, context: c), 1)
        XCTAssertThrowsError(try store.redeem(prize, context: c)); XCTAssertEqual(try store.balance(p.id, context: c), 1)
        try store.prize(profile: p.id, existing: prize, name: "New title", cost: 1, context: c); try store.archive(prize, context: c)
        XCTAssertThrowsError(try store.redeem(prize, context: c)); XCTAssertEqual(try store.events(p.id, context: c).last?.title, "Story")
    }
    func testEveryParentMutationRejectsLockedSessionButStoppingTimerIsAllowed() throws {
        let (c, p, gate, store) = try fixture(); try store.setEnabled(true, profile: p.id, context: c); try store.prize(profile: p.id, name: "Game", cost: 1, context: c)
        let prize = try XCTUnwrap(c.fetch(FetchDescriptor<RewardPrize>()).first); gate.lock()
        XCTAssertThrowsError(try store.setEnabled(false, profile: p.id, context: c)); XCTAssertThrowsError(try store.prize(profile: p.id, name: "X", cost: 1, context: c))
        XCTAssertThrowsError(try store.archive(prize, context: c)); XCTAssertThrowsError(try store.redeem(prize, context: c)); XCTAssertThrowsError(try store.startTimer(profile: p.id, minutes: 1, context: c))
        XCTAssertNoThrow(try store.stopTimer(profile: p.id, context: c)); XCTAssertFalse(c.hasChanges)
    }
    func testPausedRedemptionAndInvalidArchivedPrizeEditsAreRejected() throws {
        let (c, p, _, store) = try fixture()
        try store.prize(profile: p.id, name: "Game", cost: 1, context: c)
        let prize = try XCTUnwrap(c.fetch(FetchDescriptor<RewardPrize>()).first)
        XCTAssertThrowsError(try store.redeem(prize, context: c)); try store.archive(prize, context: c)
        XCTAssertThrowsError(try store.prize(profile: p.id, existing: prize, name: "Changed", cost: 1, context: c))
        XCTAssertEqual(prize.name, "Game"); XCTAssertFalse(c.hasChanges)
    }
    func testPrizeLimitsAndInvalidLedgerFailWithoutMutation() throws {
        let (c, p, _, store) = try fixture()
        XCTAssertThrowsError(try store.prize(profile: p.id, name: "", cost: 0, context: c))
        for i in 0..<20 { try store.prize(profile: p.id, name: "Prize \(i)", cost: 1, context: c) }
        XCTAssertThrowsError(try store.prize(profile: p.id, name: "Too many", cost: 1, context: c))
        c.insert(RewardEvent(key: "bad", profileID: p.id, at: Date(), delta: 1, sequence: 2, title: "Bad")); try c.save()
        XCTAssertThrowsError(try store.balance(p.id, context: c))
    }
    func testFailedAwardAndRedemptionSaveRollBackOnlyRewardWorkAndCanRetry() throws {
        var fail = false
        let (c, p, _, store) = try fixture(save: { c in if fail { throw CocoaError(.fileWriteOutOfSpace) }; try c.save() }); let now = ReportFixture.now
        try store.setEnabled(true, profile: p.id, context: c, now: now); try add(c, at: now)
        fail = true; XCTAssertThrowsError(try store.sync(p.id, context: c, now: now)); XCTAssertEqual(try c.fetchCount(FetchDescriptor<RewardEvent>()), 0); XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputEntry>()), 1)
        fail = false; XCTAssertEqual(try store.sync(p.id, context: c, now: now), 3); try store.prize(profile: p.id, name: "Game", cost: 3, context: c)
        fail = true; XCTAssertThrowsError(try store.redeem(XCTUnwrap(c.fetch(FetchDescriptor<RewardPrize>()).first), context: c)); XCTAssertEqual(try store.balance(p.id, context: c), 3)
    }
    func testTimerDeadlineDoesNotRestartOnReadAndStopNeedsNoParent() throws {
        let (c, p, gate, store) = try fixture(); let now = ReportFixture.now
        XCTAssertThrowsError(try store.startTimer(profile: p.id, minutes: 1, context: c, now: now))
        try store.setEnabled(true, profile: p.id, context: c, now: now); try store.startTimer(profile: p.id, minutes: 2, context: c, now: now)
        let row = try XCTUnwrap(store.settings(p.id, context: c)); XCTAssertEqual(row.timerEnd, now.addingTimeInterval(120))
        XCTAssertEqual(RewardRules.remaining(start: row.timerStart, end: row.timerEnd, now: now.addingTimeInterval(90)), 30)
        gate.lock(); try store.stopTimer(profile: p.id, context: c); XCTAssertNil(row.timerEnd)
    }
}
