import Foundation

struct OutputObservation {
    var color: OutputColor = .lightBrown
    var persistent = false
    var newBloodAppearance = false
    var otherStomaConcern = false
    var flow: OutputFlow = .usual
    var crampsOrPain = false
    var nausea = false
    var severePainOrVomiting = false
    var stoppedOutput = false
    var heavyBleeding = false
}
enum FlagSeverity: Int, Comparable {
    case review, urgent
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}
struct CareFlag: Identifiable {
    let id: String
    let severity: FlagSeverity
    let content: RuleText
}
struct DailyOutput: Identifiable {
    let date: Date
    let total: Double
    let count: Int
    var id: Date { date }
}
struct OutputRange: Equatable {
    let lower: Double
    let upper: Double
    let personalized: Bool
}
struct ReminderTime: Codable, Hashable, Identifiable, Comparable {
    let minuteOfDay: Int
    var id: Int { minuteOfDay }
    var hour: Int { minuteOfDay / 60 }
    var minute: Int { minuteOfDay % 60 }
    init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.minuteOfDay = hour * 60 + minute
    }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.minuteOfDay < rhs.minuteOfDay }
}
enum CareRules {
    static func flags(for o: OutputObservation) -> [CareFlag] {
        var result: [CareFlag] = []
        if o.stoppedOutput && (o.crampsOrPain || o.nausea || o.severePainOrVomiting) {
            result.append(.init(id: "blockage", severity: .urgent, content: ClinicalContent.blockage))
        } else if o.stoppedOutput {
            result.append(.init(id: "stopped", severity: .review, content: ClinicalContent.stopped))
        }
        if (o.crampsOrPain || o.nausea) && !o.stoppedOutput && !o.severePainOrVomiting && !o.heavyBleeding {
            result.append(.init(id: "symptoms", severity: .review, content: ClinicalContent.symptoms))
        }
        if o.heavyBleeding || o.severePainOrVomiting {
            result.append(.init(id: "urgent-symptoms", severity: .urgent, content: ClinicalContent.urgent))
        }
        if o.flow == .forced { result.append(.init(id: "forced", severity: .review, content: ClinicalContent.forced)) }
        let colorFlag: Bool
        switch o.color {
        case .lightBrown, .darkBrown, .green: colorFlag = false
        case .yellow: colorFlag = o.persistent
        case .red: colorFlag = o.newBloodAppearance
        case .black: colorFlag = true
        case .pale: colorFlag = o.persistent || o.otherStomaConcern
        }
        if colorFlag, let content = ClinicalContent.colors[o.color] {
            result.append(.init(id: "color-\(o.color.rawValue)", severity: .review, content: content))
        }
        return result.sorted { $0.severity > $1.severity }
    }
    static func validPersonalRange(lower: Double?, upper: Double?) -> Bool {
        guard let lower, let upper else { return lower == nil && upper == nil }
        return lower.isFinite && upper.isFinite && lower >= 0 && upper > lower && upper <= 100_000
    }
    static func outputRange(type: OstomyType, lower: Double?, upper: Double?) -> OutputRange {
        if let lower, let upper, validPersonalRange(lower: lower, upper: upper) {
            return .init(lower: lower, upper: upper, personalized: true)
        }
        let r = ClinicalContent.outputReference(for: type)
        return .init(lower: r.lower, upper: r.upper, personalized: false)
    }
    static func validAmount(_ amount: Double, output: Bool) -> Bool {
        amount.isFinite && (output ? amount >= 0 : amount > 0) && amount <= 100_000
    }
    static func milliliters(amount: Double, unit: String) -> Double { unit == "US fl oz" ? amount * 29.5735295625 : amount }
    static func dailyOutput(_ entries: [(Date, Double)], ending end: Date, days: Int, calendar: Calendar = .current) -> [DailyOutput] {
        guard days > 0, days <= 366 else { return [] }
        let today = calendar.startOfDay(for: end)
        return (0..<days).reversed().compactMap { offset in
            guard let start = calendar.date(byAdding: .day, value: -offset, to: today), let finish = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
            let matching = entries.filter { $0.0 >= start && $0.0 < finish }
            return DailyOutput(date: start, total: matching.reduce(0) { $0 + $1.1 }, count: matching.count)
        }
    }
    static func normalizedReminders(_ times: [ReminderTime]) -> [ReminderTime] {
        Array(Set(times.filter { (0..<1440).contains($0.minuteOfDay) })).sorted()
    }
}
