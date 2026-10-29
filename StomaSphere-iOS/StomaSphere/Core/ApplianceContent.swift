import Foundation

enum CareItem: String, Codable, CaseIterable, Identifiable {
    case wafer, pouch, unit
    var id: String { rawValue }
    var name: String { switch self { case .wafer: return "Wafer"; case .pouch: return "Pouch"; case .unit: return "Whole unit" } }
    var stockName: String { switch self { case .wafer: return "Wafers"; case .pouch: return "Pouches"; case .unit: return "One-piece units" } }
    var symbol: String { self == .wafer ? "shield" : "shippingbox" }
}
struct ApplianceRule: Identifiable {
    let system: ApplianceSystem
    let item: CareItem
    let allowed: ClosedRange<Int>
    let defaultValue: Int
    let timesPerDay: Bool
    let source: ContentSource
    let needsClinicianReview: Bool
    var id: String { ApplianceRules.key(system, item) }
    var rangeLabel: String { "\(allowed.lowerBound)–\(allowed.upperBound) \(timesPerDay ? "times per day" : "days")" }
    func intervalLabel(_ value: Int) -> String {
        timesPerDay ? "\(value) \(value == 1 ? "time" : "times") daily · every \(24 / max(1, value)) hours" : "Every \(value) \(value == 1 ? "day" : "days")"
    }
}
enum ApplianceContent {
    static let source = ContentSource(id: "phase2-brief", title: "StomaSphere Phase 2 requirements & project brief", url: nil, review: "Needs clinician review")
    static let rules: [ApplianceRule] = [
        .init(system: .twoPiece, item: .wafer, allowed: 3...5, defaultValue: 4, timesPerDay: false, source: source, needsClinicianReview: true),
        .init(system: .twoPiece, item: .pouch, allowed: 1...3, defaultValue: 2, timesPerDay: false, source: source, needsClinicianReview: true),
        .init(system: .onePiece, item: .unit, allowed: 1...3, defaultValue: 2, timesPerDay: false, source: source, needsClinicianReview: true),
        .init(system: .closedEnd, item: .pouch, allowed: 1...3, defaultValue: 2, timesPerDay: true, source: source, needsClinicianReview: true)
    ]
    static let scheduleNote = "These prototype intervals need clinician review. Follow your child’s care team and product instructions; do not wait for a reminder if a change is needed sooner."
    static let stockNote = "Enter what is on hand at the counting time. A newer count takes priority over corrections to earlier change entries."
    static let defaultThreshold = 3
    static let maximumStock = 100_000
    static let notificationDelay: TimeInterval = 60
}
