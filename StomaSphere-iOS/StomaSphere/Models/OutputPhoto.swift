import Foundation
import SwiftData

// A separate model keeps output photographs out of tissue comparisons and AI.
@Model final class OutputPhoto {
    @Attribute(.unique) var id: UUID
    var outputID: UUID
    var fileName: String
    var pendingDeletion: Bool = false
    init(outputID: UUID, fileName: String) {
        id = UUID(); self.outputID = outputID; self.fileName = fileName
    }
}

struct OutputDraft {
    var amount: Double
    var at: Date
    var consistency: OutputConsistency
    var observation: OutputObservation
    var notes: String
    var emptyings: Int?
    init(entry: OutputEntry) {
        amount = entry.amountML; at = entry.timestamp; consistency = entry.consistency
        observation = entry.observation; notes = entry.notes; emptyings = entry.emptyingCount
    }
    func apply(to entry: OutputEntry) {
        entry.amountML = amount; entry.timestamp = at; entry.consistency = consistency
        entry.observation = observation; entry.notes = notes; entry.emptyingCount = emptyings
    }
}
