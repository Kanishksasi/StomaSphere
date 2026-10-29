import Foundation
import SwiftData

@Model final class RewardSettings {
    @Attribute(.unique) var profileID: UUID
    var enabled: Bool
    var enabledAt: Date
    var excludedIDs: Data
    var timerMinutes: Int
    var timerID: UUID?
    var timerStart: Date?
    var timerEnd: Date?
    init(profileID: UUID, at: Date, excluded: Data) {
        self.profileID = profileID; enabled = true; enabledAt = at; excludedIDs = excluded; timerMinutes = RewardContent.defaultMinutes
    }
}
@Model final class RewardPrize {
    @Attribute(.unique) var id: UUID
    var profileID: UUID
    var name: String
    var cost: Int
    var archived: Bool
    init(profileID: UUID, name: String, cost: Int) { id = UUID(); self.profileID = profileID; self.name = name; self.cost = cost; archived = false }
}
@Model final class RewardEvent {
    @Attribute(.unique) var key: String
    var profileID: UUID
    var at: Date
    var delta: Int
    var sequence: Int
    var title: String
    var sourceID: UUID?
    var prizeID: UUID?
    init(key: String, profileID: UUID, at: Date, delta: Int, sequence: Int, title: String, sourceID: UUID? = nil, prizeID: UUID? = nil) {
        self.key = key; self.profileID = profileID; self.at = at; self.delta = delta; self.sequence = sequence; self.title = title; self.sourceID = sourceID; self.prizeID = prizeID
    }
}
