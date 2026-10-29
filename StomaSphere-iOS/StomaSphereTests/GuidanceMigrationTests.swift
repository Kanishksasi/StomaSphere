import XCTest
import SwiftData
@testable import StomaSphere

@MainActor final class GuidanceMigrationTests: XCTestCase {
    func testAdditivePhase3DiskMigrationKeepsNotebookAndGuidanceSurvivesReopen() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Care.store"), vault = MemoryGuidanceVault()
        let files = try LocalPhotoFiles(root: directory.appendingPathComponent("photos"))
        var photoID = UUID()
        do {
            let old = Schema([CareProfile.self, IntakeEntry.self, OutputEntry.self, CarePreferences.self, ApplianceSchedule.self, ApplianceChange.self, SupplyItem.self, SupplyCount.self, PhotoEntry.self])
            let container = try ModelContainer(for: old, configurations: ModelConfiguration(schema: old, url: url, cloudKitDatabase: .none)); let c = ModelContext(container)
            let profile = CareProfile(nickname: "Fictional Phase 3", completed: true); profile.reminderMinutes = [412, 1001]; c.insert(profile)
            c.insert(OutputEntry(amountML: 75)); c.insert(IntakeEntry(kind: .fluid, name: "Water", amount: 150, unit: "mL")); try c.save()
            try CareStore.bootstrap(profile: profile, context: c)
            let photo = try PhotoJournalService(files: files).add(photo: PhotoFixture.prepared(), kind: .stoma, at: Date(), notes: "Local photo note", context: c)
            photoID = photo.id
        }
        do {
            let container = try ModelContainer(for: CareSchema.schema, configurations: ModelConfiguration(schema: CareSchema.schema, url: url, cloudKitDatabase: .none)); let c = ModelContext(container)
            let coordinator = GuidanceCoordinator(vault: vault, photos: PhotoJournalService(files: files), isolated: true)
            try coordinator.grant(mode: .offline, context: c)
            await coordinator.begin(photoID: photoID, mode: .offline, example: .visual, symptoms: .init(pain: .no, bleeding: .no, stoppedOutput: .no, fever: .no), context: c)
            XCTAssertNotNil(coordinator.result)
        }
        let container = try ModelContainer(for: CareSchema.schema, configurations: ModelConfiguration(schema: CareSchema.schema, url: url, cloudKitDatabase: .none)); let c = ModelContext(container)
        let profile = try XCTUnwrap(c.fetch(FetchDescriptor<CareProfile>()).first)
        XCTAssertEqual(profile.nickname, "Fictional Phase 3"); XCTAssertEqual(profile.reminderMinutes, [412, 1001])
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<ApplianceSchedule>()), 4)
        XCTAssertEqual(try c.fetch(FetchDescriptor<OutputEntry>()).first?.amountML, 75)
        XCTAssertEqual(try c.fetch(FetchDescriptor<IntakeEntry>()).first?.amount, 150)
        let photo = try XCTUnwrap(c.fetch(FetchDescriptor<PhotoEntry>()).first)
        XCTAssertEqual(photo.id, photoID); XCTAssertEqual(photo.notes, "Local photo note")
        XCTAssertNoThrow(try PhotoJournalService(files: files).image(photo))
        let record = try XCTUnwrap(c.fetch(FetchDescriptor<GuidanceRecord>()).first)
        XCTAssertEqual(record.rubricVersion, GuidanceContent.version); XCTAssertTrue(record.isExample)
        XCTAssertEqual(try JSONDecoder().decode(GuidanceOutcome.self, from: record.outcomeData).disposition, .carePlan)
        XCTAssertTrue(GuidanceCoordinator(vault: vault, isolated: true).hasConsent(mode: .offline, context: c))
    }
}
