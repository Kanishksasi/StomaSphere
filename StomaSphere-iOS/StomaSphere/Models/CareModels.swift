import Foundation
import SwiftData

@Model final class CareProfile {
    @Attribute(.unique) var id: UUID
    var nickname: String
    var ostomyRaw: String
    var systemRaw: String
    var completedOnboarding: Bool
    var remindersEnabled: Bool
    var reminderMinutes: [Int]
    var personalLower: Double?
    var personalUpper: Double?
    var isDemo: Bool
    var createdAt: Date
    init(nickname: String = "", ostomy: OstomyType = .ileostomy, system: ApplianceSystem = .twoPiece, completed: Bool = false, demo: Bool = false) {
        id = UUID(); self.nickname = nickname; ostomyRaw = ostomy.rawValue; systemRaw = system.rawValue
        completedOnboarding = completed; remindersEnabled = false; reminderMinutes = [540, 780, 1080]
        isDemo = demo; createdAt = Date()
    }
    var ostomy: OstomyType { get { OstomyType(rawValue: ostomyRaw) ?? .ileostomy } set { ostomyRaw = newValue.rawValue } }
    var system: ApplianceSystem { get { ApplianceSystem(rawValue: systemRaw) ?? .twoPiece } set { systemRaw = newValue.rawValue } }
    var displayName: String { nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "your family" : nickname }
    var outputRange: OutputRange { CareRules.outputRange(type: ostomy, lower: personalLower, upper: personalUpper) }
}
@Model final class IntakeEntry {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    var name: String
    var amount: Double
    var unit: String
    var timestamp: Date
    var barcode: String?
    var mealPhotoID: UUID?
    var mealPreparation: String?
    var mealIngredients: String?
    var isSample: Bool
    init(kind: IntakeKind, name: String, amount: Double, unit: String, timestamp: Date = Date(), barcode: String? = nil, isSample: Bool = false) {
        id = UUID(); kindRaw = kind.rawValue; self.name = name; self.amount = amount; self.unit = unit
        self.timestamp = timestamp; self.barcode = barcode; self.isSample = isSample
    }
    var kind: IntakeKind { get { IntakeKind(rawValue: kindRaw) ?? .food } set { kindRaw = newValue.rawValue } }
    var fluidML: Double { kind == .fluid ? CareRules.milliliters(amount: amount, unit: unit) : 0 }
}
@Model final class OutputEntry {
    @Attribute(.unique) var id: UUID
    var amountML: Double
    // Nil preserves the fact that frequency was not explicitly recorded in older logs.
    var emptyingCount: Int?
    var timestamp: Date
    var consistencyRaw: String
    var colorRaw: String
    var flowRaw: String
    var persistentColor: Bool
    var newBloodAppearance: Bool
    var otherStomaConcern: Bool
    var crampsOrPain: Bool
    var nausea: Bool
    var severePainOrVomiting: Bool
    var stoppedOutput: Bool
    var heavyBleeding: Bool
    var notes: String
    var isSample: Bool
    init(amountML: Double, timestamp: Date = Date(), consistency: OutputConsistency = .porridge, observation: OutputObservation = .init(), notes: String = "", isSample: Bool = false) {
        id = UUID(); self.amountML = amountML; self.timestamp = timestamp; consistencyRaw = consistency.rawValue
        colorRaw = observation.color.rawValue; flowRaw = observation.flow.rawValue
        persistentColor = observation.persistent; newBloodAppearance = observation.newBloodAppearance
        otherStomaConcern = observation.otherStomaConcern; crampsOrPain = observation.crampsOrPain
        nausea = observation.nausea; severePainOrVomiting = observation.severePainOrVomiting
        stoppedOutput = observation.stoppedOutput; heavyBleeding = observation.heavyBleeding
        self.notes = notes; self.isSample = isSample
    }
    var consistency: OutputConsistency { get { OutputConsistency(rawValue: consistencyRaw) ?? .porridge } set { consistencyRaw = newValue.rawValue } }
    var observation: OutputObservation {
        get { .init(color: OutputColor(rawValue: colorRaw) ?? .lightBrown, persistent: persistentColor, newBloodAppearance: newBloodAppearance, otherStomaConcern: otherStomaConcern, flow: OutputFlow(rawValue: flowRaw) ?? .usual, crampsOrPain: crampsOrPain, nausea: nausea, severePainOrVomiting: severePainOrVomiting, stoppedOutput: stoppedOutput, heavyBleeding: heavyBleeding) }
        set { colorRaw = newValue.color.rawValue; persistentColor = newValue.persistent; newBloodAppearance = newValue.newBloodAppearance; otherStomaConcern = newValue.otherStomaConcern; flowRaw = newValue.flow.rawValue; crampsOrPain = newValue.crampsOrPain; nausea = newValue.nausea; severePainOrVomiting = newValue.severePainOrVomiting; stoppedOutput = newValue.stoppedOutput; heavyBleeding = newValue.heavyBleeding }
    }
    var flags: [CareFlag] { CareRules.flags(for: observation) }
}
