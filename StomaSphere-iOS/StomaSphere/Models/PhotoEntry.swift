import Foundation
import SwiftData

@Model final class PhotoEntry {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    var timestamp: Date
    var notes: String
    var fileName: String
    var pixelWidth: Int
    var pixelHeight: Int
    var isSample: Bool
    var pendingDeletion: Bool = false
    init(id: UUID = UUID(), kind: PhotoKind, timestamp: Date, notes: String, fileName: String, width: Int, height: Int, isSample: Bool = false) {
        self.id = id; kindRaw = kind.rawValue; self.timestamp = timestamp; self.notes = notes
        self.fileName = fileName; pixelWidth = width; pixelHeight = height; self.isSample = isSample
    }
    var kind: PhotoKind { get { PhotoKind(rawValue: kindRaw) ?? .stoma } set { kindRaw = newValue.rawValue } }
    var snapshot: PhotoSnapshot { .init(id: id, kind: kind, timestamp: timestamp, pendingDeletion: pendingDeletion) }
}
