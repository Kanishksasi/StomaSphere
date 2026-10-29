import XCTest
import SwiftData
import PDFKit
import ImageIO
@testable import StomaSphere

private final class MemoryReportStorage: ReportFileStorage {
    var data: [UUID: Data] = [:]
    var failMake = false
    var failRemove = false
    func make(_ data: Data) throws -> ReportFile {
        if failMake { throw ReportError.storage }
        let id = UUID(); self.data[id] = data; return .init(id: id, url: URL(fileURLWithPath: "/tmp/" + id.uuidString + "/Report.pdf"))
    }
    func remove(_ file: ReportFile) throws { if failRemove { throw ReportError.storage }; data[file.id] = nil }
    func sweep(keeping files: [ReportFile]) throws {
        if failRemove { throw ReportError.storage }
        let kept = Set(files.map(\.id)); data = data.filter { kept.contains($0.key) }
    }
}
@MainActor final class ReportServiceTests: XCTestCase {
    private func setup() throws -> (ModelContainer, ModelContext, CareProfile) {
        let schema = CareSchema.schema
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let c = ModelContext(container); c.autosaveEnabled = false
        let profile = CareProfile(nickname: "PRIVATE_NAME", completed: true); c.insert(profile)
        c.insert(IntakeEntry(kind: .food, name: "Rice", amount: 1, unit: "serving", timestamp: ReportFixture.now, barcode: "PRIVATE_BARCODE"))
        c.insert(OutputEntry(amountML: 25, timestamp: ReportFixture.now, notes: "PRIVATE_OUTPUT_NOTE")); try c.save()
        return (container, c, profile)
    }
    func testCreateIsReadOnlyAndExcludedPrivateFieldsNeverEnterPDF() throws {
        let (_, c, profile) = try setup(); let files = MemoryReportStorage(); let service = ReportService(files: files)
        let document = try service.create(profileID: profile.id, options: ReportFixture.options, context: c, now: ReportFixture.now, calendar: ReportFixture.calendar)
        let text = try XCTUnwrap(PDFDocument(data: document.data)?.string)
        for value in ["PRIVATE_NAME", "PRIVATE_BARCODE", "PRIVATE_OUTPUT_NOTE"] { XCTAssertFalse(text.contains(value)); XCTAssertNil(document.data.range(of: Data(value.utf8))) }
        XCTAssertFalse(c.hasChanges); XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputEntry>()), 1); XCTAssertEqual(files.data.count, 1)
        service.release(document); service.release(document); XCTAssertTrue(files.data.isEmpty)
    }
    func testShareCancellationCleansOnlyCopyAndDoesNotLoseNotebookOrPreview() throws {
        let (_, c, profile) = try setup(); let files = MemoryReportStorage(); let service = ReportService(files: files)
        let document = try service.create(profileID: profile.id, options: ReportFixture.options, context: c, now: ReportFixture.now)
        let share = try service.makeShare(document, context: c); XCTAssertEqual(files.data.count, 2)
        service.cleanup(); XCTAssertEqual(files.data.count, 2)
        service.finishShare(share, completed: true); let status = service.status; service.finishShare(share)
        XCTAssertEqual(service.status, status); XCTAssertEqual(files.data.count, 1); XCTAssertEqual(try c.fetchCount(FetchDescriptor<OutputEntry>()), 1)
        service.release(document); XCTAssertTrue(files.data.isEmpty)
    }
    func testNewFutureLogEditsAndPhotoDeletionMakePreviewStaleBeforeShare() throws {
        for mutation in 0..<3 {
            let (_, c, profile) = try setup(); let files = MemoryReportStorage(); let service = ReportService(files: files)
            let photo = PhotoEntry(kind: .stoma, timestamp: ReportFixture.now, notes: "", fileName: UUID().uuidString + ".jpg", width: 80, height: 40); c.insert(photo); try c.save()
            let document = try service.create(profileID: profile.id, options: ReportFixture.options, context: c, now: ReportFixture.now)
            switch mutation {
            case 0: c.insert(OutputEntry(amountML: 1, timestamp: ReportFixture.now.addingTimeInterval(1)))
            case 1: try c.fetch(FetchDescriptor<OutputEntry>()).first?.amountML = 40
            default: photo.pendingDeletion = true
            }
            try c.save(); XCTAssertThrowsError(try service.makeShare(document, context: c)); XCTAssertEqual(files.data.count, 1)
        }
    }
    func testMissingPhotosRenderPlaceholderAndNotDeletedMetadata() throws {
        let (_, c, profile) = try setup(); let files = MemoryReportStorage(); let service = ReportService(files: files)
        c.insert(PhotoEntry(kind: .skin, timestamp: ReportFixture.now, notes: "PRIVATE_PHOTO_NOTE", fileName: UUID().uuidString + ".jpg", width: 80, height: 40)); try c.save()
        var options = ReportFixture.options; options.includePhotos = true
        let document = try service.create(profileID: profile.id, options: options, context: c, now: ReportFixture.now)
        XCTAssertTrue(PDFDocument(data: document.data)?.string?.contains("Photo unavailable") == true)
        XCTAssertFalse(PDFDocument(data: document.data)?.string?.contains("PRIVATE_PHOTO_NOTE") == true)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 1)
    }
    func testWriteAndCleanupFailuresAreRetryableWithoutNotebookMutation() throws {
        let (_, c, profile) = try setup(); let files = MemoryReportStorage(); let service = ReportService(files: files)
        files.failMake = true
        XCTAssertThrowsError(try service.create(profileID: profile.id, options: ReportFixture.options, context: c, now: ReportFixture.now)); XCTAssertTrue(service.cleanupPending)
        files.failMake = false; let doc = try service.create(profileID: profile.id, options: ReportFixture.options, context: c, now: ReportFixture.now)
        files.failRemove = true; service.release(doc); XCTAssertTrue(service.cleanupPending); XCTAssertEqual(files.data.count, 1)
        files.failRemove = false; service.cleanup(); XCTAssertFalse(service.cleanupPending); XCTAssertTrue(files.data.isEmpty); XCTAssertFalse(c.hasChanges)
    }
    func testHistoryOutsidePeriodStillInvalidatesButExcludedNotesDoNot() throws {
        let (_, c, profile) = try setup(); let service = ReportService(files: MemoryReportStorage())
        let document = try service.create(profileID: profile.id, options: ReportFixture.options, context: c, now: ReportFixture.now)
        let output = try XCTUnwrap(c.fetch(FetchDescriptor<OutputEntry>()).first); output.notes = "A private update"; try c.save()
        let share = try service.makeShare(document, context: c); service.finishShare(share)
        c.insert(OutputEntry(amountML: 1, timestamp: ReportFixture.now.addingTimeInterval(-86400 * 30))); try c.save()
        XCTAssertThrowsError(try service.makeShare(document, context: c))
    }
}
final class ReportFileTests: XCTestCase {
    private func root() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    func testGenericFileNameBackupExclusionAndConfinement() throws {
        let dir = root(); defer { try? FileManager.default.removeItem(at: dir) }
        let files = try LocalReportFiles(root: dir), file = try files.make(Data("PDF test bytes".utf8))
        XCTAssertEqual(file.url.lastPathComponent, "Report.pdf"); XCTAssertEqual(try dir.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        XCTAssertThrowsError(try files.remove(.init(id: UUID(), url: URL(fileURLWithPath: "/tmp/OUTSIDE/Report.pdf"))))
        try files.remove(file); try files.remove(file); XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
    }
    func testSweepProtectsActiveCopiesAndRemovesInterruptedCopiesOnly() throws {
        let dir = root(); defer { try? FileManager.default.removeItem(at: dir) }
        let files = try LocalReportFiles(root: dir), active = try files.make(Data()), abandoned = try files.make(Data())
        let unmanaged = dir.appendingPathComponent("leave-me.txt"); try Data("keep".utf8).write(to: unmanaged)
        try files.sweep(keeping: [active])
        XCTAssertTrue(FileManager.default.fileExists(atPath: active.url.path)); XCTAssertFalse(FileManager.default.fileExists(atPath: abandoned.url.path)); XCTAssertTrue(FileManager.default.fileExists(atPath: unmanaged.path))
    }
    func testSymlinkFolderCannotDeleteOutsideData() throws {
        let dir = root(), outside = root(); defer { try? FileManager.default.removeItem(at: dir); try? FileManager.default.removeItem(at: outside) }
        let files = try LocalReportFiles(root: dir); try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        let sentinel = outside.appendingPathComponent("keep.txt"); try Data("keep".utf8).write(to: sentinel)
        let link = dir.appendingPathComponent(UUID().uuidString); try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        XCTAssertThrowsError(try files.remove(.init(id: UUID(), url: link.appendingPathComponent("Report.pdf")))); XCTAssertTrue(FileManager.default.fileExists(atPath: sentinel.path))
    }
    func testOversizedPDFIsRejectedBeforeWriting() throws {
        let dir = root(); defer { try? FileManager.default.removeItem(at: dir) }; let files = try LocalReportFiles(root: dir)
        XCTAssertThrowsError(try files.make(Data(repeating: 0, count: ReportContent.maxPDFBytes + 1)))
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
    }
}
