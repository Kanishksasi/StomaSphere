import XCTest
import SwiftData
import ImageIO
import UniformTypeIdentifiers
import UIKit
@testable import StomaSphere

final class PhotoRuleTests: XCTestCase {
    func testNotesDatesAndUnicodeValidation() throws {
        let now = Date()
        XCTAssertEqual(try PhotoRules.validate(date: now, notes: " \nA small note\n ", now: now), "A small note")
        XCTAssertEqual(try PhotoRules.validate(date: now, notes: String(repeating: "💚", count: 1000), now: now).count, 1000)
        XCTAssertThrowsError(try PhotoRules.validate(date: now, notes: String(repeating: "a", count: 1001), now: now))
        XCTAssertThrowsError(try PhotoRules.validate(date: now.addingTimeInterval(1), notes: "", now: now))
        XCTAssertThrowsError(try PhotoRules.validate(date: Date(timeIntervalSince1970: .nan), notes: "", now: now))
    }
    func testTimelinesFilterTypePendingDeletionAndSortByDate() {
        let now = Date()
        let a = PhotoSnapshot(id: UUID(), kind: .stoma, timestamp: now)
        let b = PhotoSnapshot(id: UUID(), kind: .skin, timestamp: now)
        let c = PhotoSnapshot(id: UUID(), kind: .stoma, timestamp: now.addingTimeInterval(-1))
        let d = PhotoSnapshot(id: UUID(), kind: .stoma, timestamp: now, pendingDeletion: true)
        XCTAssertEqual(PhotoRules.timeline(kind: .stoma, photos: [c, b, d, a]), [a, c])
    }
    func testComparisonRequiresExactlyTwoDistinctActivePhotosOfOneType() throws {
        let now = Date()
        let a = PhotoSnapshot(id: UUID(), kind: .stoma, timestamp: now)
        let b = PhotoSnapshot(id: UUID(), kind: .stoma, timestamp: now.addingTimeInterval(-10))
        let skin = PhotoSnapshot(id: UUID(), kind: .skin, timestamp: now)
        let deleted = PhotoSnapshot(id: UUID(), kind: .stoma, timestamp: now, pendingDeletion: true)
        XCTAssertEqual(try PhotoRules.comparison(ids: [a.id, b.id], kind: .stoma, photos: [a, b, skin, deleted]), [b, a])
        for ids: Set<UUID> in [[], [a.id], [a.id, skin.id], [a.id, deleted.id], [a.id, UUID()], [a.id, b.id, skin.id]] {
            XCTAssertThrowsError(try PhotoRules.comparison(ids: ids, kind: .stoma, photos: [a, b, skin, deleted]))
        }
    }
    func testSelectionTogglesAndRejectsThirdPhotoOrWrongType() throws {
        let photos = (0..<3).map { _ in PhotoSnapshot(id: UUID(), kind: .skin, timestamp: Date()) }
        let selected: Set<UUID> = [photos[0].id, photos[1].id]
        XCTAssertEqual(try PhotoRules.toggled(id: photos[0].id, selected: selected, kind: .skin, photos: photos), [photos[1].id])
        XCTAssertThrowsError(try PhotoRules.toggled(id: photos[2].id, selected: selected, kind: .skin, photos: photos))
        XCTAssertThrowsError(try PhotoRules.toggled(id: photos[0].id, selected: [], kind: .stoma, photos: photos))
    }
    func testOnlyCanonicalOpaqueFileNamesAreAccepted() {
        XCTAssertTrue(PhotoRules.validFileName(UUID().uuidString + ".jpg"))
        for name in ["../photo.jpg", "/private/photo.jpg", "photo.jpg", "x.png", UUID().uuidString.lowercased() + ".jpg", UUID().uuidString + ".jpg/../x"] { XCTAssertFalse(PhotoRules.validFileName(name)) }
    }
}
@MainActor enum PhotoFixture {
    static func data(width: Int = 80, height: Int = 40, orientation: Int = 1, metadata: Bool = false) throws -> Data {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: f).image { r in
            UIColor.blue.setFill(); r.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
            UIColor.green.setFill(); r.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
        }
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        var props: [CFString: Any] = [kCGImagePropertyOrientation: orientation, kCGImageDestinationLossyCompressionQuality: 1.0]
        if metadata {
            props[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: 40.0, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 80.0, kCGImagePropertyGPSLongitudeRef: "W"]
            props[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifUserComment: "PRIVATE_SOURCE_COMMENT"]
            props[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFModel: "PRIVATE_CAMERA_MODEL"]
        }
        CGImageDestinationAddImage(destination, try XCTUnwrap(image.cgImage), props as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination)); return data as Data
    }
    static func prepared() throws -> PreparedPhoto { try PhotoImageProcessor.prepare(data: data()) }
    static func props(_ data: Data) throws -> [CFString: Any] {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        return try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }
}
@MainActor final class PhotoImageTests: XCTestCase {
    func testGPSExifCommentsAndCameraDetailsAreRemoved() throws {
        let raw = try PhotoFixture.data(metadata: true)
        XCTAssertNotNil(try PhotoFixture.props(raw)[kCGImagePropertyGPSDictionary])
        let output = try PhotoImageProcessor.prepare(data: raw)
        let props = try PhotoFixture.props(output.data)
        XCTAssertNil(props[kCGImagePropertyGPSDictionary])
        XCTAssertNil((props[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifUserComment])
        XCTAssertNil((props[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel])
    }
    func testOrientationIsAppliedBeforeMetadataRemoval() throws {
        let output = try PhotoImageProcessor.prepare(data: PhotoFixture.data(orientation: 6))
        XCTAssertEqual(output.width, 40); XCTAssertEqual(output.height, 80)
        let props = try PhotoFixture.props(output.data)
        XCTAssertEqual((props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1, 1)
        let image = try PhotoImageProcessor.image(data: output.data)
        XCTAssertEqual(image.size.width, 40); XCTAssertEqual(image.size.height, 80)
    }
    func testLargeImageIsDownsampledWithAspectRatioPreserved() throws {
        let output = try PhotoImageProcessor.prepare(data: PhotoFixture.data(width: 3000, height: 1500))
        XCTAssertEqual(output.width, 2048); XCTAssertEqual(output.height, 1024)
        let thumbnail = try PhotoImageProcessor.image(data: output.data, edge: 200)
        XCTAssertLessThanOrEqual(max(thumbnail.size.width, thumbnail.size.height), 200)
    }
    func testInvalidEmptyAndOversizedDataAreRejected() {
        XCTAssertThrowsError(try PhotoImageProcessor.prepare(data: Data()))
        XCTAssertThrowsError(try PhotoImageProcessor.prepare(data: Data("not an image".utf8)))
        XCTAssertThrowsError(try PhotoImageProcessor.prepare(data: Data(repeating: 0, count: PhotoContent.maxInputBytes + 1)))
    }
}
private final class MemoryPhotoFiles: PhotoFiles {
    var data: [String: Data] = [:]
    var failWrite = false
    var failRemove = false
    var failList = false
    func write(_ data: Data, name: String) throws { self.data[name] = data; if failWrite { throw CocoaError(.fileWriteOutOfSpace) } }
    func read(_ name: String) throws -> Data { guard let value = data[name] else { throw CocoaError(.fileNoSuchFile) }; return value }
    func remove(_ name: String) throws { if failRemove { throw CocoaError(.fileWriteNoPermission) }; data.removeValue(forKey: name) }
    func managedNames() throws -> Set<String> { if failList { throw CocoaError(.fileReadNoPermission) }; return Set(data.keys.filter(PhotoRules.validFileName)) }
}
@MainActor final class PhotoStoreTests: XCTestCase {
    private func fixture(save: @escaping (ModelContext) throws -> Void = { try $0.save() }) throws -> (ModelContext, MemoryPhotoFiles, PhotoJournalService) {
        let schema = CareSchema.schema
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let files = MemoryPhotoFiles(); return (ModelContext(container), files, PhotoJournalService(files: files, save: save))
    }
    private func add(_ service: PhotoJournalService, _ context: ModelContext) throws -> PhotoEntry { try service.add(photo: PhotoFixture.prepared(), kind: .stoma, at: Date(), notes: "Local note", context: context) }
    func testSavingPhotoPersistsMetadataAndExactlyOneFile() throws {
        let (c, files, service) = try fixture(); let entry = try add(service, c)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 1); XCTAssertEqual(files.data.count, 1)
        XCTAssertTrue(PhotoRules.validFileName(entry.fileName)); XCTAssertEqual(entry.pixelWidth, 80)
        XCTAssertNoThrow(try service.image(entry))
    }
    func testFailedMetadataSaveCleansNewImage() throws {
        let (c, files, service) = try fixture(save: { _ in throw CocoaError(.fileWriteOutOfSpace) })
        XCTAssertThrowsError(try add(service, c)); XCTAssertTrue(files.data.isEmpty)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 0)
    }
    func testPartialWriteFailureNeverCreatesRowAndOrphanCleanupCanRetry() throws {
        let (c, files, service) = try fixture(); files.failWrite = true; files.failRemove = true
        XCTAssertThrowsError(try add(service, c)); XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 0)
        XCTAssertTrue(service.cleanupPending); XCTAssertEqual(files.data.count, 1)
        files.failRemove = false; service.reconcile(context: c)
        XCTAssertFalse(service.cleanupPending); XCTAssertTrue(files.data.isEmpty)
    }
    func testDeleteRemovesRowAndFile() throws {
        let (c, files, service) = try fixture(); let entry = try add(service, c)
        try service.delete(entry, context: c)
        XCTAssertTrue(files.data.isEmpty); XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 0)
    }
    func testFileDeletionFailureLeavesHiddenTombstoneAndRetries() throws {
        let (c, files, service) = try fixture(); let entry = try add(service, c); files.failRemove = true
        try service.delete(entry, context: c)
        let entries = try c.fetch(FetchDescriptor<PhotoEntry>())
        XCTAssertEqual(entries.count, 1); XCTAssertTrue(entry.pendingDeletion); XCTAssertTrue(service.cleanupPending)
        XCTAssertTrue(PhotoRules.timeline(kind: .stoma, photos: entries.map(\.snapshot)).isEmpty)
        XCTAssertEqual(files.data.count, 1)
        files.failRemove = false; service.reconcile(context: c)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 0); XCTAssertTrue(files.data.isEmpty); XCTAssertFalse(service.cleanupPending)
    }
    func testFailedDeletionMetadataCommitKeepsPhotoAccessible() throws {
        var fail = false
        let (c, files, service) = try fixture(save: { context in if fail { throw CocoaError(.fileWriteOutOfSpace) }; try context.save() })
        let entry = try add(service, c); fail = true
        XCTAssertThrowsError(try service.delete(entry, context: c))
        XCTAssertFalse(entry.pendingDeletion); XCTAssertEqual(files.data.count, 1); XCTAssertNoThrow(try service.image(entry))
    }
    func testFailureAfterFileRemovalRetainsRetryableTombstone() throws {
        var saves = 0
        let (c, files, service) = try fixture(save: { context in saves += 1; if saves == 3 { throw CocoaError(.fileWriteOutOfSpace) }; try context.save() })
        let entry = try add(service, c); try service.delete(entry, context: c)
        XCTAssertTrue(service.cleanupPending); XCTAssertTrue(files.data.isEmpty)
        XCTAssertEqual(try ModelContext(c.container).fetch(FetchDescriptor<PhotoEntry>()).first?.pendingDeletion, true)
        service.reconcile(context: c)
        XCTAssertFalse(service.cleanupPending); XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 0)
    }
    func testReconcilePreservesActiveFilesAndUnmanagedNames() throws {
        let (c, files, service) = try fixture(); let active = try add(service, c)
        let orphan = UUID().uuidString + ".jpg"; files.data[orphan] = Data([1]); files.data["keep.txt"] = Data([2])
        service.reconcile(context: c)
        XCTAssertNotNil(files.data[active.fileName]); XCTAssertNil(files.data[orphan]); XCTAssertNotNil(files.data["keep.txt"])
    }
    func testMissingImageDoesNotEraseJournalMetadata() throws {
        let (c, files, service) = try fixture(); let entry = try add(service, c); files.data = [:]
        XCTAssertThrowsError(try service.image(entry)); service.reconcile(context: c)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 1); XCTAssertFalse(entry.pendingDeletion)
    }
    func testMetadataEditingValidatesAndRollsBackOnFailure() throws {
        var fail = false
        let (c, _, service) = try fixture(save: { context in if fail { throw CocoaError(.fileWriteOutOfSpace) }; try context.save() })
        let entry = try add(service, c); let time = entry.timestamp
        XCTAssertThrowsError(try service.edit(entry, kind: .skin, at: time.addingTimeInterval(100), notes: "bad", context: c, now: time))
        XCTAssertEqual(entry.kind, .stoma)
        fail = true
        XCTAssertThrowsError(try service.edit(entry, kind: .skin, at: time, notes: "new", context: c))
        XCTAssertEqual(entry.kind, .stoma); XCTAssertEqual(entry.notes, "Local note")
        fail = false; try service.edit(entry, kind: .skin, at: time, notes: "new", context: c)
        XCTAssertEqual(entry.kind, .skin); XCTAssertEqual(entry.notes, "new")
    }
    func testDemoSeedContainsOnlyLabeledAbstractIllustrations() throws {
        let (c, files, service) = try fixture(); try service.seedDemo(context: c)
        let entries = try c.fetch(FetchDescriptor<PhotoEntry>())
        XCTAssertEqual(entries.count, 4); XCTAssertTrue(entries.allSatisfy(\.isSample)); XCTAssertEqual(files.data.count, 4)
        XCTAssertEqual(PhotoRules.timeline(kind: .skin, photos: entries.map(\.snapshot)).count, 2)
        try service.seedDemo(context: c); XCTAssertEqual(files.data.count, 4)
    }
}

@MainActor final class PhotoFileTests: XCTestCase {
    private func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true); return root
    }
    func testDiskFilesAreConfinedAndBackupExcluded() throws {
        let parent = try directory(); defer { try? FileManager.default.removeItem(at: parent) }
        let root = parent.appendingPathComponent("vault"); let files = try LocalPhotoFiles(root: root)
        XCTAssertEqual(try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        let name = UUID().uuidString + ".jpg"; let bytes = try PhotoFixture.prepared().data
        try files.write(bytes, name: name); XCTAssertEqual(try files.read(name), bytes)
        XCTAssertEqual(try files.managedNames(), [name])
        for invalid in ["../outside.jpg", "/tmp/outside.jpg", "photo.jpg"] {
            XCTAssertThrowsError(try files.write(bytes, name: invalid)); XCTAssertThrowsError(try files.read(invalid)); XCTAssertThrowsError(try files.remove(invalid))
        }
        try files.remove(name); try files.remove(name); XCTAssertTrue(try files.managedNames().isEmpty)
    }
    func testSymlinkCannotReadOrOverwriteOutsideVault() throws {
        let parent = try directory(); defer { try? FileManager.default.removeItem(at: parent) }
        let outside = parent.appendingPathComponent("outside"); try Data("unchanged".utf8).write(to: outside)
        let files = try LocalPhotoFiles(root: parent.appendingPathComponent("vault")); let name = UUID().uuidString + ".jpg"
        try FileManager.default.createSymbolicLink(at: files.root.appendingPathComponent(name), withDestinationURL: outside)
        XCTAssertThrowsError(try files.read(name)); XCTAssertThrowsError(try files.write(Data([0]), name: name)); XCTAssertThrowsError(try files.remove(name))
        XCTAssertEqual(try Data(contentsOf: outside), Data("unchanged".utf8)); XCTAssertTrue(try files.managedNames().isEmpty)
    }
    func testShareCopiesContainOnlyImageAndCleanUpIdempotently() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let schema = CareSchema.schema
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)); let c = ModelContext(container)
        let files = MemoryPhotoFiles(); let exports = try PhotoExports(root: root.appendingPathComponent("exports"))
        let service = PhotoJournalService(files: files, exports: exports)
        let prepared = try PhotoImageProcessor.prepare(data: PhotoFixture.data(metadata: true))
        let entry = try service.add(photo: prepared, kind: .skin, at: Date(), notes: "PRIVATE_JOURNAL_NOTE_NOT_FOR_EXPORT", context: c)
        let export = try service.makeExport(entry)
        XCTAssertEqual(export.url.lastPathComponent, "Photo.jpg")
        let data = try Data(contentsOf: export.url); let props = try PhotoFixture.props(data)
        XCTAssertNil(props[kCGImagePropertyGPSDictionary]); XCTAssertNil(data.range(of: Data(entry.notes.utf8)))
        service.reconcile(context: c); XCTAssertTrue(FileManager.default.fileExists(atPath: export.url.path))
        service.finishExport(export, completed: true); let message = service.message
        service.finishExport(export); XCTAssertEqual(service.message, message)
        XCTAssertFalse(FileManager.default.fileExists(atPath: export.url.path)); XCTAssertEqual(files.data.count, 1)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 1)
    }
    func testInterruptedExportsAreSweptWithoutRemovingActiveCopy() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let exports = try PhotoExports(root: root)
        let abandoned = try exports.make(data: PhotoFixture.prepared().data), active = try exports.make(data: PhotoFixture.prepared().data)
        try exports.sweep(keeping: [active.url])
        XCTAssertFalse(FileManager.default.fileExists(atPath: abandoned.url.path)); XCTAssertTrue(FileManager.default.fileExists(atPath: active.url.path))
        try exports.remove(active)
    }
    func testAdditivePhase2StoreMigrationAndPhotoReopen() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("Care.store"), vault = root.appendingPathComponent("photos")
        do {
            let old = Schema([CareProfile.self, IntakeEntry.self, OutputEntry.self, CarePreferences.self, ApplianceSchedule.self, ApplianceChange.self, SupplyItem.self, SupplyCount.self])
            let container = try ModelContainer(for: old, configurations: ModelConfiguration(schema: old, url: url, cloudKitDatabase: .none)); let c = ModelContext(container)
            let profile = CareProfile(nickname: "Fictional", completed: true); profile.reminderMinutes = [423, 1027]; c.insert(profile)
            c.insert(IntakeEntry(kind: .food, name: "Rice", amount: 1, unit: "serving")); try c.save()
            try CareStore.bootstrap(profile: profile, context: c)
        }
        do {
            let container = try ModelContainer(for: CareSchema.schema, configurations: ModelConfiguration(schema: CareSchema.schema, url: url, cloudKitDatabase: .none)); let c = ModelContext(container)
            let service = PhotoJournalService(files: try LocalPhotoFiles(root: vault))
            try service.add(photo: PhotoFixture.prepared(), kind: .skin, at: Date(), notes: "A local observation", context: c)
        }
        let container = try ModelContainer(for: CareSchema.schema, configurations: ModelConfiguration(schema: CareSchema.schema, url: url, cloudKitDatabase: .none)); let c = ModelContext(container)
        let entry = try XCTUnwrap(c.fetch(FetchDescriptor<PhotoEntry>()).first)
        XCTAssertEqual(entry.kind, .skin); XCTAssertEqual(entry.notes, "A local observation")
        XCTAssertNoThrow(try PhotoJournalService(files: LocalPhotoFiles(root: vault)).image(entry))
        XCTAssertEqual(try c.fetch(FetchDescriptor<CareProfile>()).first?.nickname, "Fictional"); XCTAssertEqual(try c.fetchCount(FetchDescriptor<IntakeEntry>()), 1)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<ApplianceSchedule>()), 4)
        XCTAssertEqual(try c.fetch(FetchDescriptor<CareProfile>()).first?.reminderMinutes, [423, 1027])
    }
}
@MainActor private final class TestCameraAccess: PhotoCameraAccess {
    var available = true
    var allowed = false
    var requests = 0
    func request() async -> Bool { requests += 1; return allowed }
}
@MainActor final class PhotoCameraTests: XCTestCase {
    func testUnavailableCameraDoesNotRequestPermission() async {
        let camera = TestCameraAccess(); camera.available = false
        let result = await PhotoCameraGate.resolve(camera)
        XCTAssertEqual(result, .unavailable); XCTAssertEqual(camera.requests, 0)
    }
    func testDeniedCameraCanFallBackToImport() async {
        let camera = TestCameraAccess(); let result = await PhotoCameraGate.resolve(camera)
        XCTAssertEqual(result, .denied); XCTAssertEqual(camera.requests, 1)
    }
    func testAllowedCameraCanCapture() async {
        let camera = TestCameraAccess(); camera.allowed = true
        let result = await PhotoCameraGate.resolve(camera)
        XCTAssertEqual(result, .allowed); XCTAssertEqual(camera.requests, 1)
    }
}
