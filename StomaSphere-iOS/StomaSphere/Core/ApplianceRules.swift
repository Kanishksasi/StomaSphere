import Foundation

struct ChangeSnapshot: Equatable {
    let id: UUID
    let key: String
    let at: Date
    let recordedAt: Date
    var revision: Int = 0
}
struct CountSnapshot: Equatable {
    let id: UUID
    let key: String
    let at: Date
    let recordedAt: Date
    var revision: Int = 0
    let count: Int
}
struct StockStatus: Equatable {
    let count: Int?
    let threshold: Int
    var isLow: Bool { count.map { $0 <= threshold } ?? false }
}
enum ApplianceError: LocalizedError {
    case invalidInterval, invalidStock, unknownStock, insufficientStock, invalidDate, invalidItem
    var errorDescription: String? {
        switch self {
        case .invalidInterval: return "Choose an interval within the displayed range."
        case .invalidStock: return "Enter whole-number stock and threshold values from 0 to 100,000."
        case .unknownStock: return "Supply count is unknown. Care changes can still be logged."
        case .insufficientStock: return "This inventory adjustment would leave a discrepancy. Recount supplies; care changes can still be logged."
        case .invalidDate: return "Choose a counting or change time that has already happened."
        case .invalidItem: return "Choose an item that belongs to this appliance system."
        }
    }
}
enum ApplianceRules {
    static func key(_ system: ApplianceSystem, _ item: CareItem) -> String { system.rawValue + ":" + item.rawValue }
    static func rules(for system: ApplianceSystem) -> [ApplianceRule] { ApplianceContent.rules.filter { $0.system == system } }
    static func rule(system: ApplianceSystem, item: CareItem) -> ApplianceRule? { rules(for: system).first { $0.item == item } }
    static func validInterval(_ value: Int, system: ApplianceSystem, item: CareItem) -> Bool { rule(system: system, item: item)?.allowed.contains(value) ?? false }
    static func due(from anchor: Date, value: Int, system: ApplianceSystem, item: CareItem, calendar: Calendar = .current) throws -> Date {
        guard let rule = rule(system: system, item: item), rule.allowed.contains(value) else { throw ApplianceError.invalidInterval }
        if rule.timesPerDay { return anchor.addingTimeInterval(86_400 / Double(value)) }
        guard let date = calendar.date(byAdding: .day, value: value, to: anchor) else { throw ApplianceError.invalidDate }
        return date
    }
    static func latestChange(key: String, since start: Date, changes: [ChangeSnapshot]) -> ChangeSnapshot? {
        changes.filter { $0.key == key && ($0.at >= start || $0.recordedAt >= start) }.max { earlier($0.at, $0.revision, $0.recordedAt, $0.id, $1.at, $1.revision, $1.recordedAt, $1.id) }
    }
    static func stock(key: String, threshold: Int, counts: [CountSnapshot], changes: [ChangeSnapshot]) -> StockStatus {
        let latest = counts.filter { $0.key == key }.max { earlier($0.at, $0.revision, $0.recordedAt, $0.id, $1.at, $1.revision, $1.recordedAt, $1.id) }
        guard let latest else { return .init(count: nil, threshold: threshold) }
        let used = changes.filter { $0.key == key && ($0.at > latest.at || ($0.at == latest.at && $0.revision > latest.revision)) }.count
        return .init(count: latest.count - used, threshold: threshold)
    }
    static func validateStock(key: String, counts: [CountSnapshot], changes: [ChangeSnapshot]) throws {
        guard let count = stock(key: key, threshold: 0, counts: counts, changes: changes).count else { throw ApplianceError.unknownStock }
        guard count >= 0 else { throw ApplianceError.insufficientStock }
    }
    static func validStock(_ value: Int) -> Bool { (0...ApplianceContent.maximumStock).contains(value) }
    private static func earlier(_ a: Date, _ av: Int, _ ar: Date, _ aid: UUID, _ b: Date, _ bv: Int, _ br: Date, _ bid: UUID) -> Bool {
        if a != b { return a < b }; if av != bv { return av < bv }; if ar != br { return ar < br }; return aid.uuidString < bid.uuidString
    }
}
