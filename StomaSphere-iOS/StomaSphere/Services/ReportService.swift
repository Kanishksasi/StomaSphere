import Foundation
import SwiftData
import Observation
import UIKit

struct ReportDocument: Identifiable {
    let id: UUID
    let profileID: UUID
    let snapshot: ReportSnapshot
    let options: ReportOptions
    let revision: Data
    let data: Data
    let file: ReportFile
}
@MainActor @Observable final class ReportService {
    static let shared: ReportService = {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(AppRuntime.isolatedDemo ? "StomaSphereDemoReports" : "StomaSphereReports")
        return ReportService(files: try? LocalReportFiles(root: root))
    }()
    private(set) var cleanupPending = false
    private(set) var status: String?
    @ObservationIgnored private let files: (any ReportFileStorage)?
    @ObservationIgnored private let photos: PhotoJournalService
    @ObservationIgnored private var previews: [UUID: ReportFile] = [:]
    @ObservationIgnored private var shares: [UUID: ReportFile] = [:]
    init(files: (any ReportFileStorage)?, photos: PhotoJournalService? = nil) { self.files = files; self.photos = photos ?? .shared }
    func create(profileID: UUID, options: ReportOptions, context: ModelContext, now: Date = Date(), calendar: Calendar = .current) throws -> ReportDocument {
        guard let files else { throw ReportError.storage }
        guard let profile = try context.fetch(FetchDescriptor<CareProfile>()).first(where: { $0.id == profileID }) else { throw ReportError.invalidData }
        let input = try ReportReader.read(profile: profile, context: context)
        let snapshot = try ReportRules.build(input, options: options, now: now, calendar: calendar)
        let revision: Data
        do { revision = try input.fingerprint() } catch { throw ReportError.invalidData }
        var images: [UUID: UIImage] = [:]
        if options.includePhotos {
            let entries = try context.fetch(FetchDescriptor<PhotoEntry>())
            for photo in snapshot.photos.flatMap(\.selected) {
                if let entry = entries.first(where: { $0.id == photo.id && !$0.pendingDeletion }), let image = try? photos.image(entry, edge: 600) { images[photo.id] = image }
            }
        }
        let data = try ReportRenderer.render(snapshot, images: images)
        let file: ReportFile
        do { file = try files.make(data) } catch { cleanupPending = true; throw ReportError.storage }
        let document = ReportDocument(id: UUID(), profileID: profileID, snapshot: snapshot, options: options, revision: revision, data: data, file: file)
        previews[document.id] = file; status = "Preview created locally. Nothing was shared."; return document
    }
    func makeShare(_ document: ReportDocument, context: ModelContext) throws -> ReportFile {
        guard let files else { throw ReportError.storage }
        guard let profile = try context.fetch(FetchDescriptor<CareProfile>()).first(where: { $0.id == document.profileID }), try ReportReader.read(profile: profile, context: context).fingerprint() == document.revision else { throw ReportError.stale }
        do { let file = try files.make(document.data); shares[file.id] = file; return file }
        catch { cleanupPending = true; throw ReportError.storage }
    }
    func release(_ document: ReportDocument) {
        guard let file = previews.removeValue(forKey: document.id) else { return }
        do { try files?.remove(file) } catch { cleanupPending = true; status = ReportError.storage.localizedDescription }
    }
    func finishShare(_ file: ReportFile, completed: Bool = false, failed: Bool = false) {
        guard shares.removeValue(forKey: file.id) != nil else { return }
        do { try files?.remove(file) } catch { cleanupPending = true; status = ReportError.storage.localizedDescription; return }
        status = failed ? "The share activity could not finish. Your notebook is kept." : completed ? "Share activity completed." : "Share closed. Your notebook is kept."
    }
    func eraseAll() throws {
        previews.removeAll(); shares.removeAll()
        guard let files else { throw ReportError.storage }
        try files.sweep(keeping: []); cleanupPending = false
    }
    func cleanup() {
        guard let files else { return }
        do { try files.sweep(keeping: Array(previews.values) + Array(shares.values)); cleanupPending = false }
        catch { cleanupPending = true; status = ReportError.storage.localizedDescription }
    }
}
