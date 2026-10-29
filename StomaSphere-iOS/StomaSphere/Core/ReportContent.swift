import Foundation

enum ReportContent {
    static let source = ContentSource(id: "phase5-brief", title: "Phase 5 concise care report requirements", url: nil, review: "Uses existing clinical flags; wording needs clinician review")
    static let privacy = "Preview locally, then choose where to share. Photos and nickname are optional. Output-photo attachments, notes, barcodes, credentials and AI results are excluded. Copies you share are separate from this app."
    static let disclaimer = "Educational care record, not medical advice or a diagnosis. Entries may be incomplete. Follow the child's care plan and contact the care team about current concerns."
    static let flagNames: [String: String] = ["blockage": "Possible blockage", "stopped": "Stopped output", "symptoms": "Pain / nausea", "urgent-symptoms": "Severe symptoms / bleeding", "forced": "Forced flow", "color-Yellow": "Persistent yellow", "color-Red": "New blood-like red", "color-Black": "Black output", "color-Pale / gray / clay": "Persistent pale / gray"]
    static let maxPDFBytes = 8 * 1024 * 1024
    static func clean(_ text: String, limit: Int = 70) -> String {
        let spaced = text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\t", with: " ")
        let clean = spaced.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && ![0x202A, 0x202B, 0x202D, 0x202E, 0x202C, 0x2066, 0x2067, 0x2068, 0x2069].contains(Int($0.value)) }
        let normalized = String(String.UnicodeScalarView(clean)).replacingOccurrences(of: "\u{2011}", with: "-").replacingOccurrences(of: "\u{2013}", with: "-").replacingOccurrences(of: "\u{2014}", with: "-")
        return normalized.count > limit ? String(normalized.prefix(max(0, limit - 3))) + "..." : normalized
    }
}
struct ReportOptions: Equatable {
    var days = 7
    var ending = Date()
    var includePhotos = false
    var includeNickname = false
    var includeSamples = false
}
enum ReportError: LocalizedError {
    case invalidRange, invalidData, storage, stale, invalidPDF
    var errorDescription: String? {
        switch self {
        case .invalidRange: return "Choose 7 or 14 days ending today or earlier."
        case .invalidData: return "Some included records need correction. Check the notebook before creating this report."
        case .storage: return "The temporary report could not be saved or cleaned up. Unlock your device and retry. Your notebook is kept."
        case .stale: return "The notebook or report choices changed. Create a fresh preview before sharing."
        case .invalidPDF: return "The single-page report could not be created. Your notebook is kept."
        }
    }
}
