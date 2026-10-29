import XCTest
import SwiftData
@testable import StomaSphere

@MainActor private final class FaultGuidanceVault: GuidanceVault {
    let memory = MemoryGuidanceVault()
    var failGrants = false
    var failRevokes = false
    func configuration() throws -> GuidanceConfiguration? { try memory.configuration() }
    func setConfiguration(_ config: GuidanceConfiguration?) throws { try memory.setConfiguration(config) }
    func authorization(_ mode: GuidanceMode) throws -> GuidanceAuthorization? { try memory.authorization(mode) }
    func authorize(_ mode: GuidanceMode, binding: GuidanceAuthorization?) throws {
        if (binding == nil && failRevokes) || (binding != nil && failGrants) { throw GuidanceServiceError.secureStorage }
        try memory.authorize(mode, binding: binding)
    }
}
@MainActor final class GuidanceFaultTests: XCTestCase {
    private func context() throws -> (ModelContainer, ModelContext) {
        let schema = CareSchema.schema
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(container); context.autosaveEnabled = false; return (container, context)
    }
    func testSecureGrantFailureLeavesPersistedAuditUnauthorized() throws {
        let (_, c) = try context(); let vault = FaultGuidanceVault(); vault.failGrants = true
        let service = GuidanceCoordinator(vault: vault, isolated: true)
        XCTAssertThrowsError(try service.grant(mode: .offline, context: c))
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<AIConsent>()), 1)
        XCTAssertFalse(service.hasConsent(mode: .offline, context: c))
        XCTAssertFalse(GuidanceCoordinator(vault: vault, isolated: true).hasConsent(mode: .offline, context: c))
    }
    func testAuditRevocationStillPersistsWhenKeychainDeletionFails() throws {
        let (_, c) = try context(); let vault = FaultGuidanceVault(); let service = GuidanceCoordinator(vault: vault, isolated: true)
        try service.grant(mode: .offline, context: c); vault.failRevokes = true
        XCTAssertThrowsError(try service.revoke(context: c))
        XCTAssertFalse(service.hasConsent(mode: .offline, context: c))
        XCTAssertNotNil(try vault.authorization(.offline))
        XCTAssertTrue(try c.fetch(FetchDescriptor<AIConsent>()).allSatisfy { $0.revokedAt != nil })
        XCTAssertFalse(GuidanceCoordinator(vault: vault, isolated: true).hasConsent(mode: .offline, context: c))
    }
    func testInvalidConfigurationDoesNotReplacePermissionOrKey() throws {
        let (_, c) = try context(); let vault = FaultGuidanceVault()
        let original = GuidanceConfiguration(id: UUID(), apiKey: "TEST_KEY_NOT_REAL", model: GuidanceContent.model); try vault.setConfiguration(original)
        let service = GuidanceCoordinator(vault: vault, isolated: false); try service.grant(mode: .groq, context: c)
        XCTAssertThrowsError(try service.importConfiguration(Data("{}".utf8), context: c))
        XCTAssertEqual(try vault.configuration(), original); XCTAssertTrue(service.hasConsent(mode: .groq, context: c))
    }
    func testFailedResultSaveKeepsPhotoAndDoesNotClaimSaved() async throws {
        let (_, c) = try context(); let vault = FaultGuidanceVault()
        let photo = PhotoEntry(kind: .stoma, timestamp: Date(), notes: "", fileName: UUID().uuidString + ".jpg", width: 1, height: 1)
        c.insert(photo); try c.save(); var fail = false
        let service = GuidanceCoordinator(vault: vault, isolated: true, save: { context in if fail { throw GuidanceServiceError.unavailable }; try context.save() })
        try service.grant(mode: .offline, context: c); fail = true
        await service.begin(photoID: photo.id, mode: .offline, example: .visual, symptoms: .init(pain: .no, bleeding: .no, stoppedOutput: .no, fever: .no), context: c)
        XCTAssertNotNil(service.result); XCTAssertTrue(service.status?.contains("could not be saved") == true)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<GuidanceRecord>()), 0); XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 1)
    }
}
