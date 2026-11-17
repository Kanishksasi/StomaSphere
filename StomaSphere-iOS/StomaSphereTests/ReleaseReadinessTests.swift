import XCTest
import SwiftData
@testable import StomaSphere

private final class OutputTestFiles: PhotoFiles {
    var bytes: [String: Data] = [:]
    var failRemoval = false
    func write(_ data: Data, name: String) throws { bytes[name] = data }
    func read(_ name: String) throws -> Data { try XCTUnwrap(bytes[name]) }
    func remove(_ name: String) throws { if failRemoval { throw PhotoError.cleanupPending }; bytes[name] = nil }
    func managedNames() throws -> Set<String> { Set(bytes.keys) }
}
@MainActor final class ReleaseReadinessTests: XCTestCase {
    private func context() throws -> ModelContext {
        let schema = CareSchema.schema
        return ModelContext(try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)))
    }
    func testOutputAttachmentSurvivesReconcileAndReplacementDeletesOldFile() throws {
        let c = try context(), files = OutputTestFiles(), service = PhotoJournalService(files: files)
        let entry = OutputEntry(amountML: 80); entry.emptyingCount = 2; c.insert(entry)
        try service.saveOutput(entry, photo: PhotoFixture.prepared(), removePhoto: false, context: c)
        let attachment = try XCTUnwrap(service.outputPhoto(for: entry.id, context: c)); let oldFile = attachment.fileName
        service.reconcile(context: c)
        XCTAssertNoThrow(try service.image(attachment)); XCTAssertEqual(files.bytes.count, 1)
        try service.saveOutput(entry, photo: PhotoFixture.prepared(), removePhoto: false, context: c)
        XCTAssertNil(files.bytes[oldFile]); XCTAssertEqual(files.bytes.count, 1)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputPhoto>()), 1)
        XCTAssertEqual(entry.emptyingCount, 2)
    }
    func testOutputSaveFailureRollsBackPhotoAndMetadata() throws {
        let c = try context(), files = OutputTestFiles()
        let entry = OutputEntry(amountML: 80); c.insert(entry); try c.save()
        let service = PhotoJournalService(files: files, save: { _ in throw PhotoError.saveFailed })
        var draft = OutputDraft(entry: entry); draft.amount = 120
        XCTAssertThrowsError(try service.saveOutput(entry, draft: draft, photo: PhotoFixture.prepared(), removePhoto: false, context: c))
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputPhoto>()), 0); XCTAssertTrue(files.bytes.isEmpty)
        XCTAssertEqual(entry.amountML, 80)
    }
    func testOutputDeleteKeepsRetryablePhotoTombstoneOnFileFailure() throws {
        let c = try context(), files = OutputTestFiles(), service = PhotoJournalService(files: files)
        let entry = OutputEntry(amountML: 0); c.insert(entry)
        try service.saveOutput(entry, photo: PhotoFixture.prepared(), removePhoto: false, context: c)
        files.failRemoval = true; try service.deleteOutput(entry, context: c)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputEntry>()), 0)
        XCTAssertEqual(try c.fetch(FetchDescriptor<OutputPhoto>()).first?.pendingDeletion, true)
        XCTAssertTrue(service.cleanupPending)
        files.failRemoval = false; service.reconcile(context: c)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputPhoto>()), 0); XCTAssertTrue(files.bytes.isEmpty)
    }
    func testBulkSampleRemovalReclaimsOrphanedOutputPhoto() throws {
        let c = try context(), files = OutputTestFiles(), service = PhotoJournalService(files: files)
        let entry = OutputEntry(amountML: 10, isSample: true); c.insert(entry)
        try service.saveOutput(entry, photo: PhotoFixture.prepared(), removePhoto: false, context: c)
        c.delete(entry); try c.save()
        service.reconcile(context: c)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputPhoto>()), 0)
        XCTAssertTrue(files.bytes.isEmpty)
    }
    func testNotebookDeletionRetriesAfterRestartAndErasesAllModels() throws {
        let c = try context(), files = OutputTestFiles(), service = PhotoJournalService(files: files)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        defer { defaults.removeObject(forKey: "notebookDeletionPending") }
        let profile = CareProfile(completed: true); c.insert(profile); try c.save()
        try CareStore.bootstrap(profile: profile, context: c)
        c.insert(IntakeEntry(kind: .food, name: "Private", amount: 1, unit: "serving"))
        c.insert(CareGoal(profileID: profile.id, period: .week, periodKey: 20261026, title: "Private goal"))
        c.insert(MealPlanRule(profileID: profile.id, food: "Private food rule", avoid: true, preparation: "", ingredients: "", maximumGrams: nil))
        try MealJournal.save(PhotoFixture.prepared(), foods: [MealFoodDraft(name: "Private food", amount: 30)], timestamp: Date(), context: c)
        try CareStore.record(system: .twoPiece, item: .pouch, at: Date(), context: c)
        c.insert(SupplyCount(key: ApplianceRules.key(.twoPiece, .pouch), count: 3, countedAt: Date(), kind: .monthly))
        c.insert(AIConsent(mode: .offline, configurationID: UUID(), model: "fixed-example"))
        c.insert(try GuidanceRecord(photoID: UUID(), mode: .offline, model: "fixed-example", example: true, outcome: .init(disposition: .contact, reason: .unavailable)))
        try RewardStore.seedDemo(profile: profile.id, context: c)
        let entry = OutputEntry(amountML: 10); c.insert(entry)
        try service.saveOutput(entry, photo: PhotoFixture.prepared(), removePhoto: false, context: c)
        _ = try service.add(photo: PhotoFixture.prepared(), kind: .skin, at: Date(), notes: "Private", context: c)
        var credentialsCleared = false, exportsCleared = false, noticesCleared = false
        files.failRemoval = true
        let deletion = NotebookDeletion(defaults: defaults, photos: service, credentials: { credentialsCleared = true }, exports: { exportsCleared = true }, notifications: { noticesCleared = true })
        deletion.erase(context: c)
        XCTAssertTrue(deletion.pending); XCTAssertNotNil(deletion.error)
        XCTAssertTrue(credentialsCleared && exportsCleared && noticesCleared)
        files.failRemoval = false
        let restarted = NotebookDeletion(defaults: defaults, photos: service, credentials: {}, exports: {}, notifications: {})
        XCTAssertTrue(restarted.pending); restarted.erase(context: c); XCTAssertFalse(restarted.pending)
        XCTAssertTrue(files.bytes.isEmpty)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<CareProfile>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<IntakeEntry>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputEntry>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputPhoto>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<CarePreferences>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<ApplianceSchedule>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<SupplyItem>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<SupplyCount>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<ApplianceChange>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<AIConsent>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<GuidanceRecord>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<RewardSettings>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<RewardPrize>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<RewardEvent>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<CareGoal>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<MealPhoto>()), 0)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<MealPlanRule>()), 0)
    }
    func testCredentialFailureKeepsNotebookClosedUntilRetry() throws {
        let c = try context(); c.insert(CareProfile()); try c.save()
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        defer { defaults.removeObject(forKey: "notebookDeletionPending") }
        let service = PhotoJournalService(files: OutputTestFiles())
        let deletion = NotebookDeletion(defaults: defaults, photos: service, credentials: { throw PhotoError.storageUnavailable }, exports: {}, notifications: {})
        deletion.erase(context: c)
        XCTAssertTrue(deletion.pending); XCTAssertEqual(try c.fetchCount(FetchDescriptor<CareProfile>()), 1)
    }
    func testFrequencyFingerprintAndReportDistinguishUnknownAndZero() throws {
        let c = try context(), profile = CareProfile(completed: true); c.insert(profile)
        let entry = OutputEntry(amountML: 0); c.insert(entry); try c.save()
        let original = try ReportReader.read(profile: profile, context: c)
        entry.emptyingCount = 0; try c.save()
        let explicitZero = try ReportReader.read(profile: profile, context: c)
        XCTAssertNotEqual(try original.fingerprint(), try explicitZero.fingerprint())
        let unknown = try ReportRules.build(original, options: ReportOptions(), now: Date())
        let known = try ReportRules.build(explicitZero, options: ReportOptions(), now: Date())
        XCTAssertEqual(unknown.days.reduce(0) { $0 + $1.unknownFrequency }, 1)
        XCTAssertEqual(known.days.reduce(0) { $0 + $1.unknownFrequency }, 0)
        XCTAssertEqual(known.days.reduce(0) { $0 + $1.emptyings }, 0)
    }
    func testProductionProviderCannotSendEvenWithRuntimeOverride() async throws {
        #if !DEBUG
        let provider = GroqVisionProvider(config: GuidanceConfiguration(id: UUID(), apiKey: "test-only-no-credential", model: GuidanceContent.model), runtimeAllowsNetwork: true)
        let request = GuidanceRequest(jpeg: try PhotoFixture.prepared().data, symptoms: .init(), context: .empty)
        do { _ = try await provider.response(for: request); XCTFail("Release must block AI transport") }
        catch GuidanceServiceError.unavailable {}
        catch { XCTFail("Unexpected error: \(error)") }
        #endif
    }
    func testReleaseScopeIsCompileTimeBound() {
        #if DEBUG
        XCTAssertTrue(ReleaseScope.experimentalFeatures)
        #else
        XCTAssertFalse(ReleaseScope.experimentalFeatures)
        #endif
    }
}
