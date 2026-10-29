import Foundation
import SwiftData
import Observation
import UIKit

@MainActor @Observable final class PhotoJournalService {
    static let shared: PhotoJournalService = {
        let manager = FileManager.default
        let root = AppRuntime.isolatedDemo ? manager.temporaryDirectory.appendingPathComponent("StomaSphereDemoPhotoVault") : URL.applicationSupportDirectory.appendingPathComponent("StomaSphere/Photos")
        do {
            let files = try LocalPhotoFiles(root: root)
            if AppRuntime.isolatedDemo { for name in try files.managedNames() { try files.remove(name) } }
            let exports = try? PhotoExports(root: manager.temporaryDirectory.appendingPathComponent(AppRuntime.isolatedDemo ? "StomaSphereDemoPhotoExports" : "StomaSpherePhotoExports"))
            return PhotoJournalService(files: files, exports: exports)
        } catch { return PhotoJournalService(unavailable: true) }
    }()
    private(set) var message: String?
    private(set) var cleanupPending = false
    var available: Bool { files != nil }
    @ObservationIgnored private let files: (any PhotoFiles)?
    @ObservationIgnored private let exports: PhotoExports?
    @ObservationIgnored private let save: (ModelContext) throws -> Void
    @ObservationIgnored private var activeExports: [UUID: PhotoExport] = [:]
    init(files: any PhotoFiles, exports: PhotoExports? = nil, save: @escaping (ModelContext) throws -> Void = { try $0.save() }) {
        self.files = files; self.exports = exports; self.save = save
    }
    private init(unavailable: Bool) { files = nil; exports = nil; save = { try $0.save() }; message = PhotoError.storageUnavailable.localizedDescription }
    @discardableResult func add(photo: PreparedPhoto, kind: PhotoKind, at: Date, notes: String, context: ModelContext, isSample: Bool = false, now: Date = Date()) throws -> PhotoEntry {
        let notes = try PhotoRules.validate(date: at, notes: notes, now: now)
        guard let files else { throw PhotoError.storageUnavailable }
        let id = UUID(), name = UUID().uuidString + ".jpg"
        do { try files.write(photo.data, name: name) }
        catch {
            do { try files.remove(name) } catch { cleanupPending = true; message = "No entry was saved. Local file cleanup is pending; tap Retry cleanup." }
            throw PhotoError.storageUnavailable
        }
        let entry = PhotoEntry(id: id, kind: kind, timestamp: at, notes: notes, fileName: name, width: photo.width, height: photo.height, isSample: isSample)
        context.insert(entry)
        do { try save(context); message = "Photo saved on this device."; return entry }
        catch {
            context.rollback()
            do { try files.remove(name) } catch { cleanupPending = true; message = "No entry was saved. Local file cleanup is pending; tap Retry cleanup." }
            throw PhotoError.saveFailed
        }
    }
    func edit(_ entry: PhotoEntry, kind: PhotoKind, at: Date, notes: String, context: ModelContext, now: Date = Date()) throws {
        let clean = try PhotoRules.validate(date: at, notes: notes, now: now)
        guard !entry.pendingDeletion else { throw PhotoError.unavailablePhoto }
        let oldKind = entry.kind, oldAt = entry.timestamp, oldNotes = entry.notes
        entry.kind = kind; entry.timestamp = at; entry.notes = clean
        do { try save(context); message = "Photo details updated." }
        catch { context.rollback(); entry.kind = oldKind; entry.timestamp = oldAt; entry.notes = oldNotes; throw PhotoError.saveFailed }
    }
    func delete(_ entry: PhotoEntry, context: ModelContext) throws {
        guard !entry.pendingDeletion else { reconcile(context: context); return }
        entry.pendingDeletion = true
        do { try save(context) }
        catch { context.rollback(); entry.pendingDeletion = false; throw PhotoError.saveFailed }
        reconcile(context: context)
        message = cleanupPending ? PhotoError.cleanupPending.localizedDescription : "Photo and journal entry removed."
    }
    func image(_ entry: PhotoEntry, edge: Int = 2048) throws -> UIImage {
        guard !entry.pendingDeletion, let files else { throw PhotoError.unavailablePhoto }
        do { return try PhotoImageProcessor.image(data: files.read(entry.fileName), edge: edge) }
        catch { throw PhotoError.unavailablePhoto }
    }
    func makeExport(_ entry: PhotoEntry) throws -> PhotoExport {
        guard !entry.pendingDeletion, let files, let exports else { throw PhotoError.storageUnavailable }
        let data: Data
        do { data = try files.read(entry.fileName) } catch { throw PhotoError.unavailablePhoto }
        // Re-normalize the explicit export so even a replaced/corrupt local file cannot leak source metadata.
        let sanitized = try PhotoImageProcessor.prepare(data: data)
        let export = try exports.make(data: sanitized.data); activeExports[export.id] = export; return export
    }
    func dataForGuidance(_ entry: PhotoEntry) throws -> Data {
        guard !entry.pendingDeletion, let files else { throw PhotoError.unavailablePhoto }
        return try PhotoImageProcessor.prepare(data: files.read(entry.fileName)).data
    }
    func finishExport(_ export: PhotoExport, completed: Bool = false, failed: Bool = false) {
        guard activeExports.removeValue(forKey: export.id) != nil else { return }
        do { try exports?.remove(export) }
        catch { cleanupPending = true; message = "The temporary photo copy needs cleanup. Tap Retry cleanup."; return }
        message = failed ? "The save/share activity could not finish. Your local photo is kept." : completed ? "Save/share activity completed." : "Share closed. Your local photo is kept."
    }
    func reconcile(context: ModelContext) {
        guard let files else { message = PhotoError.storageUnavailable.localizedDescription; return }
        var failed = false
        do {
            let entries = try context.fetch(FetchDescriptor<PhotoEntry>())
            for entry in entries where entry.pendingDeletion {
                do {
                    try files.remove(entry.fileName)
                    let records = try context.fetch(FetchDescriptor<GuidanceRecord>()).filter { $0.photoID == entry.id }
                    records.forEach(context.delete); context.delete(entry)
                } catch { failed = true }
            }
            if context.hasChanges { do { try save(context) } catch { context.rollback(); failed = true } }
            // Sample removal and other bulk record deletion can bypass deleteOutput.
            // A missing output is itself a durable cleanup marker across relaunches.
            let outputIDs = Set(try context.fetch(FetchDescriptor<OutputEntry>()).map(\.id))
            for attachment in try context.fetch(FetchDescriptor<OutputPhoto>()) where attachment.pendingDeletion || !outputIDs.contains(attachment.outputID) {
                do { try files.remove(attachment.fileName); context.delete(attachment) } catch { failed = true }
            }
            if context.hasChanges { do { try save(context) } catch { context.rollback(); failed = true } }
            let refs = Set(try context.fetch(FetchDescriptor<PhotoEntry>()).map(\.fileName) + context.fetch(FetchDescriptor<OutputPhoto>()).map(\.fileName))
            for name in try files.managedNames().subtracting(refs) { do { try files.remove(name) } catch { failed = true } }
            do { try exports?.sweep(keeping: Set(activeExports.values.map(\.url))) } catch { failed = true }
        } catch { failed = true }
        cleanupPending = failed
        if failed { message = "Local photo cleanup is pending. Unlock your device and tap Retry cleanup." }
        else if message?.contains("cleanup") == true { message = "Local photo cleanup completed." }
    }
    func outputPhoto(for id: UUID, context: ModelContext) throws -> OutputPhoto? {
        try context.fetch(FetchDescriptor<OutputPhoto>()).first { $0.outputID == id && !$0.pendingDeletion }
    }
    func image(_ attachment: OutputPhoto) throws -> UIImage {
        guard !attachment.pendingDeletion, let files else { throw PhotoError.unavailablePhoto }
        return try PhotoImageProcessor.image(data: files.read(attachment.fileName), edge: 800)
    }
    // Save the care record, photo reference and deletion tombstones in one transaction.
    // File cleanup can be retried after a crash without losing the care record.
    func saveOutput(_ entry: OutputEntry, draft: OutputDraft? = nil, photo: PreparedPhoto?, removePhoto: Bool, context: ModelContext) throws {
        var written: String?
        let original = OutputDraft(entry: entry)
        do {
            if let draft {
                guard CareRules.validAmount(draft.amount, output: true), draft.at <= Date(), draft.emptyings.map({ (0...100).contains($0) }) ?? true else { throw PhotoError.saveFailed }
                draft.apply(to: entry)
            }
            let previous = try outputPhoto(for: entry.id, context: context)
            if let photo {
                guard let files else { throw PhotoError.storageUnavailable }
                let name = UUID().uuidString + ".jpg"; written = name
                try files.write(photo.data, name: name)
                context.insert(OutputPhoto(outputID: entry.id, fileName: name))
            }
            if photo != nil || removePhoto { previous?.pendingDeletion = true }
            try save(context)
        } catch {
            context.rollback(); original.apply(to: entry)
            if let written { do { try files?.remove(written) } catch { cleanupPending = true } }
            throw PhotoError.saveFailed
        }
        reconcile(context: context)
    }
    func deleteOutput(_ entry: OutputEntry, context: ModelContext) throws {
        do {
            for attachment in try context.fetch(FetchDescriptor<OutputPhoto>()) where attachment.outputID == entry.id { attachment.pendingDeletion = true }
            context.delete(entry); try save(context)
        } catch { context.rollback(); throw PhotoError.saveFailed }
        reconcile(context: context)
    }
    func eraseExports() throws {
        guard let exports else { throw PhotoError.storageUnavailable }
        activeExports.removeAll()
        try exports.sweep(keeping: [])
    }
    func seedDemo(context: ModelContext, now: Date = Date()) throws {
        guard try context.fetchCount(FetchDescriptor<PhotoEntry>()) == 0 else { return }
        for kind in PhotoKind.allCases {
            for index in 1...2 {
                let prepared = try PhotoImageProcessor.prepare(data: DemoPhotoArtwork.data(kind: kind, index: index))
                try add(photo: prepared, kind: kind, at: now.addingTimeInterval(Double(index - 3) * 86_400), notes: "Abstract demo illustration. Not a patient photo.", context: context, isSample: true, now: now)
            }
        }
    }
}
