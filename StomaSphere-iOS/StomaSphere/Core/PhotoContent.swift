import Foundation

enum PhotoKind: String, CaseIterable, Codable, Identifiable {
    case stoma = "Stoma", skin = "Surrounding skin"
    var id: String { rawValue }
    var shortTitle: String { self == .stoma ? "Stoma" : "Skin" }
}
enum PhotoContent {
    static let source = ContentSource(id: "phase3-brief", title: "StomaSphere Phase 3 photo-journal requirements", url: nil, review: "Educational wording needs clinician review")
    static let journalNote = "A visual record, not an assessment. Nothing is analyzed automatically. Share changes or concerns with your child’s care team."
    static let comparisonNote = "Lighting, angle, and distance can change how a photo looks. This comparison does not assess health."
    static let shareNote = "Only this photo is included. Your profile, dates, notes, and logs stay in the app. Saving to Photos may sync according to your personal Photos settings."
    static let maxInputBytes = 20 * 1024 * 1024
    static let maxSourcePixels = 100_000_000
    static let maxSourceEdge = 30_000
    static let maxStoredEdge = 2048
    static let maxNotes = 1000
}
struct PhotoSnapshot: Identifiable, Equatable {
    let id: UUID
    let kind: PhotoKind
    let timestamp: Date
    var pendingDeletion = false
}
enum PhotoError: LocalizedError {
    case invalidImage, imageTooLarge, invalidDate, notesTooLong, invalidSelection, selectionFull, invalidPath, storageUnavailable, unavailablePhoto, saveFailed, cleanupPending
    var errorDescription: String? {
        switch self {
        case .invalidImage: return "This image couldn’t be read. Choose a still photo in a supported format."
        case .imageTooLarge: return "Choose a photo under 20 MB and 100 megapixels."
        case .invalidDate: return "Choose a photo date and time that has already happened."
        case .notesTooLong: return "Keep notes to 1,000 characters or fewer."
        case .invalidSelection: return "Choose two different photos from the same timeline."
        case .selectionFull: return "Choose up to two photos. Deselect one to choose another."
        case .invalidPath: return "This photo’s local file reference is invalid."
        case .storageUnavailable: return "Local photo storage is unavailable. No photo was saved. Try again after unlocking your device."
        case .unavailablePhoto: return "This photo is unavailable. Try again after unlocking your device. The journal entry has been kept."
        case .saveFailed: return "Your photo changes couldn’t be saved. Please try again."
        case .cleanupPending: return "The entry was removed, but local cleanup is pending. Tap Retry cleanup."
        }
    }
}
enum PhotoRules {
    static func validate(date: Date, notes: String, now: Date) throws -> String {
        guard date.timeIntervalSince1970.isFinite, date <= now else { throw PhotoError.invalidDate }
        let clean = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count <= PhotoContent.maxNotes else { throw PhotoError.notesTooLong }
        return clean
    }
    static func timeline(kind: PhotoKind, photos: [PhotoSnapshot]) -> [PhotoSnapshot] {
        photos.filter { $0.kind == kind && !$0.pendingDeletion }.sorted { $0.timestamp == $1.timestamp ? $0.id.uuidString < $1.id.uuidString : $0.timestamp > $1.timestamp }
    }
    static func comparison(ids: Set<UUID>, kind: PhotoKind, photos: [PhotoSnapshot]) throws -> [PhotoSnapshot] {
        let selected = timeline(kind: kind, photos: photos).filter { ids.contains($0.id) }
        guard ids.count == 2, selected.count == 2 else { throw PhotoError.invalidSelection }
        return selected.sorted { $0.timestamp == $1.timestamp ? $0.id.uuidString < $1.id.uuidString : $0.timestamp < $1.timestamp }
    }
    static func toggled(id: UUID, selected: Set<UUID>, kind: PhotoKind, photos: [PhotoSnapshot]) throws -> Set<UUID> {
        var result = selected
        if result.contains(id) { result.remove(id); return result }
        guard timeline(kind: kind, photos: photos).contains(where: { $0.id == id }) else { throw PhotoError.invalidSelection }
        guard result.count < 2 else { throw PhotoError.selectionFull }
        result.insert(id); return result
    }
    static func validFileName(_ name: String) -> Bool {
        guard name.hasSuffix(".jpg"), let uuid = UUID(uuidString: String(name.dropLast(4))) else { return false }
        return name == uuid.uuidString + ".jpg"
    }
}
