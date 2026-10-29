import Foundation
import SwiftData

enum GuidanceMode: String, Codable, CaseIterable, Identifiable {
    case offline = "Offline example", groq = "Groq vision"
    var id: String { rawValue }
}
@Model final class AIConsent {
    @Attribute(.unique) var id: UUID
    var scopeRaw: String
    var configurationID: UUID
    var model: String
    var version: String
    var grantedAt: Date
    var revokedAt: Date?
    init(mode: GuidanceMode, configurationID: UUID, model: String, at: Date = Date()) {
        id = UUID(); scopeRaw = mode.rawValue; self.configurationID = configurationID; self.model = model
        version = GuidanceContent.consentVersion; grantedAt = at
    }
}
@Model final class GuidanceRecord {
    @Attribute(.unique) var id: UUID
    var photoID: UUID
    var createdAt: Date
    var provider: String
    var model: String
    var rubricVersion: String
    var isExample: Bool
    var outcomeData: Data
    init(photoID: UUID, mode: GuidanceMode, model: String, example: Bool, outcome: GuidanceOutcome, at: Date = Date()) throws {
        id = UUID(); self.photoID = photoID; createdAt = at; provider = model == "local-guardrail" ? "Local safety prompt" : mode.rawValue; self.model = model
        rubricVersion = GuidanceContent.version; isExample = example; outcomeData = try JSONEncoder().encode(outcome)
    }
}

struct GuidanceOutputRevision: Equatable {
    let id: UUID
    let timestamp: Date
    let amount: Double
    let consistency: String
    let color: String
    let flags: [String]
}
@MainActor enum GuidanceContextBuilder {
    static func revision(outputs: [OutputEntry]) -> [GuidanceOutputRevision] {
        outputs.sorted { $0.id.uuidString < $1.id.uuidString }.map {
            .init(id: $0.id, timestamp: $0.timestamp, amount: $0.amountML, consistency: $0.consistencyRaw, color: $0.colorRaw, flags: $0.flags.map(\.id).sorted())
        }
    }
    static func make(outputs: [OutputEntry], now: Date) -> GuidanceContext {
        let start = now.addingTimeInterval(-86_400)
        let valid = outputs.filter { $0.timestamp >= start && $0.timestamp <= now && CareRules.validAmount($0.amountML, output: true) }
            .sorted { $0.timestamp == $1.timestamp ? $0.id.uuidString < $1.id.uuidString : $0.timestamp > $1.timestamp }
        let flags = valid.flatMap(\.flags)
        let recent = valid.prefix(20).map { item in
            GuidanceOutput(minutesAgo: max(0, Int(now.timeIntervalSince(item.timestamp) / 60)), amountML: item.amountML, consistency: item.consistency.rawValue, color: item.colorRaw, flagIDs: item.flags.map(\.id).sorted())
        }
        return GuidanceContext(windowHours: 24, loggedCount: valid.count, totalLoggedML: valid.reduce(0) { $0 + $1.amountML }, recent: recent, flagIDs: Array(Set(flags.map(\.id))).sorted(), urgentFlag: flags.contains { $0.severity == .urgent })
    }
}
