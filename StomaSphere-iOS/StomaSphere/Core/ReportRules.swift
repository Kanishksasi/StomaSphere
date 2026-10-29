import Foundation
import SwiftData

struct ReportIntake: Codable, Equatable { let id: UUID; let at: Date; let kind: String; let name: String; let amount: Double; let unit: String; let sample: Bool }
struct ReportOutput: Codable, Equatable { let id: UUID; let at: Date; let amount: Double; let color: String; let flags: [ReportFlag]; let sample: Bool; var emptyings: Int? = nil }
struct ReportFlag: Codable, Equatable { let id: String; let urgent: Bool }
struct ReportChange: Codable, Equatable { let id: UUID; let key: String; let at: Date; let recorded: Date; let revision: Int; let sample: Bool }
struct ReportCount: Codable, Equatable { let id: UUID; let key: String; let at: Date; let recorded: Date; let revision: Int; let count: Int; let sample: Bool }
struct ReportSupply: Codable, Equatable { let key: String; let threshold: Int }
struct ReportPhoto: Codable, Equatable { let id: UUID; let kind: String; let at: Date; let filename: String; let sample: Bool; let deleted: Bool }
struct ReportInput: Codable, Equatable {
    let nickname: String; let ostomy: String; let system: String
    var intakes: [ReportIntake]; var outputs: [ReportOutput]; var changes: [ReportChange]; var counts: [ReportCount]; var supplies: [ReportSupply]; var photos: [ReportPhoto]
    // Raw revisions include new/future/out-of-window rows so a captured report cannot accidentally stay exportable after edits.
    func fingerprint() throws -> Data {
        var copy = self
        copy.intakes.sort { $0.id.uuidString < $1.id.uuidString }; copy.outputs.sort { $0.id.uuidString < $1.id.uuidString }
        copy.changes.sort { $0.id.uuidString < $1.id.uuidString }; copy.counts.sort { $0.id.uuidString < $1.id.uuidString }
        copy.supplies.sort { $0.key < $1.key }; copy.photos.sort { $0.id.uuidString < $1.id.uuidString }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]; return try encoder.encode(copy)
    }
}
struct ReportDay: Equatable { let date: Date; let fluids: Double; let fluidEntries: Int; let output: Double; let outputEntries: Int; let foods: Int; var emptyings: Int = 0; var unknownFrequency: Int = 0 }
struct ReportFlagTotal: Equatable { let id: String; let title: String; let count: Int; let urgent: Bool }
struct ReportChangeTotal: Equatable { let label: String; let count: Int; let latest: Date }
struct ReportStock: Equatable { let label: String; let count: Int?; let threshold: Int? }
struct ReportPhotoGroup: Equatable { let kind: PhotoKind; let total: Int; let selected: [ReportPhoto] }
struct ReportSnapshot: Equatable {
    let generated: Date; let start: Date; let ending: Date; let timezone: String; let nickname: String?; let ostomy: String; let system: String
    let days: [ReportDay]; let foodSummary: String; let flags: [ReportFlagTotal]; let flaggedEntries: Int; let urgentEntries: Int
    let changes: [ReportChangeTotal]; let stocks: [ReportStock]; let photos: [ReportPhotoGroup]; let includesPhotos: Bool; let sampleRecords: Int
    var fluids: Double { days.reduce(0) { $0 + $1.fluids } }
    var output: Double { days.reduce(0) { $0 + $1.output } }
    var foods: Int { days.reduce(0) { $0 + $1.foods } }
}
enum ReportRules {
    static func build(_ input: ReportInput, options: ReportOptions, now: Date, calendar: Calendar = .current) throws -> ReportSnapshot {
        guard [7, 14].contains(options.days), now.timeIntervalSince1970.isFinite, options.ending.timeIntervalSince1970.isFinite,
              calendar.startOfDay(for: options.ending) <= calendar.startOfDay(for: now),
              let finish = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: options.ending)),
              let start = calendar.date(byAdding: .day, value: -options.days, to: finish) else { throw ReportError.invalidRange }
        func included(_ date: Date, _ sample: Bool) -> Bool { date >= start && date < finish && date <= now && (options.includeSamples || !sample) }
        let intakes = input.intakes.filter { included($0.at, $0.sample) }, outputs = input.outputs.filter { included($0.at, $0.sample) }
        guard OstomyType(rawValue: input.ostomy) != nil, ApplianceSystem(rawValue: input.system) != nil,
              intakes.allSatisfy({ CareRules.validAmount($0.amount, output: false) && IntakeKind(rawValue: $0.kind) != nil && ($0.kind != IntakeKind.fluid.rawValue || (["mL", "US fl oz"].contains($0.unit) && CareRules.validAmount(CareRules.milliliters(amount: $0.amount, unit: $0.unit), output: false))) }),
              outputs.allSatisfy({ CareRules.validAmount($0.amount, output: true) && ($0.emptyings == nil || (0...100).contains($0.emptyings!)) && OutputColor(rawValue: $0.color) != nil && $0.flags.allSatisfy { ReportContent.flagNames[$0.id] != nil } }) else { throw ReportError.invalidData }
        let days: [ReportDay] = try (0..<options.days).map { index in
            guard let day = calendar.date(byAdding: .day, value: index, to: start), let next = calendar.date(byAdding: .day, value: 1, to: day) else { throw ReportError.invalidRange }
            let entries = intakes.filter { $0.at >= day && $0.at < next }, out = outputs.filter { $0.at >= day && $0.at < next }
            let fluids = entries.filter { $0.kind == IntakeKind.fluid.rawValue }
            return .init(date: day, fluids: fluids.reduce(0) { $0 + CareRules.milliliters(amount: $1.amount, unit: $1.unit) }, fluidEntries: fluids.count, output: out.reduce(0) { $0 + $1.amount }, outputEntries: out.count, foods: entries.filter { $0.kind == IntakeKind.food.rawValue }.count, emptyings: out.compactMap(\.emptyings).reduce(0, +), unknownFrequency: out.filter { $0.emptyings == nil }.count)
        }
        var flagCounts: [String: (Int, Bool)] = [:]
        for output in outputs { for flag in output.flags { let prior = flagCounts[flag.id] ?? (0, false); flagCounts[flag.id] = (prior.0 + 1, prior.1 || flag.urgent) } }
        let flags = flagCounts.map { ReportFlagTotal(id: $0.key, title: ReportContent.flagNames[$0.key] ?? "Other logged concern", count: $0.value.0, urgent: $0.value.1) }.sorted { $0.urgent == $1.urgent ? $0.id < $1.id : $0.urgent && !$1.urgent }
        let inPeriodChanges = input.changes.filter { included($0.at, $0.sample) }
        let changes = ApplianceContent.rules.compactMap { rule -> ReportChangeTotal? in
            let entries = inPeriodChanges.filter { $0.key == rule.id }; guard let last = entries.map(\.at).max() else { return nil }
            return .init(label: "\(rule.system.rawValue): \(rule.item.name)", count: entries.count, latest: last)
        }
        let currentCounts = input.counts.filter { $0.at <= now && (options.includeSamples || !$0.sample) }
        let currentChanges = input.changes.filter { $0.at <= now && (options.includeSamples || !$0.sample) }
        guard currentCounts.allSatisfy({ ApplianceRules.validStock($0.count) }), input.supplies.allSatisfy({ ApplianceRules.validStock($0.threshold) }) else { throw ReportError.invalidData }
        let stocks = ApplianceRules.rules(for: ApplianceSystem(rawValue: input.system) ?? .twoPiece).map { rule -> ReportStock in
            let threshold = input.supplies.first { $0.key == rule.id }?.threshold
            let stock = ApplianceRules.stock(key: rule.id, threshold: threshold ?? 0, counts: currentCounts.map { .init(id: $0.id, key: $0.key, at: $0.at, recordedAt: $0.recorded, revision: $0.revision, count: $0.count) }, changes: currentChanges.map { .init(id: $0.id, key: $0.key, at: $0.at, recordedAt: $0.recorded, revision: $0.revision) })
            return .init(label: rule.item.stockName, count: stock.count, threshold: threshold)
        }
        let availablePhotos = input.photos.filter { !$0.deleted && included($0.at, $0.sample) }
        guard availablePhotos.allSatisfy({ PhotoKind(rawValue: $0.kind) != nil }) else { throw ReportError.invalidData }
        let photos = PhotoKind.allCases.map { kind -> ReportPhotoGroup in
            let all = availablePhotos.filter { $0.kind == kind.rawValue }.sorted { $0.at == $1.at ? $0.id.uuidString < $1.id.uuidString : $0.at < $1.at }
            let selected = options.includePhotos ? (all.count > 1 ? [all.first!, all.last!] : all) : []
            return .init(kind: kind, total: all.count, selected: selected)
        }
        let foodEntries = intakes.filter { $0.kind == IntakeKind.food.rawValue }
        let groupedFoods: [String: [ReportIntake]] = Dictionary(grouping: foodEntries, by: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) })
        let foodCounts: [(String, Int)] = groupedFoods.map { ($0.key, $0.value.count) }
        let foods = foodCounts.sorted { left, right in
            if left.1 == right.1 { return left.0 < right.0 }
            return left.1 > right.1
        }
        var foodSummary = foods.isEmpty ? "No food entries in this period." : foods.prefix(3).map { "\(ReportContent.clean($0.0, limit: 20)) (\($0.1))" }.joined(separator: "; ")
        if foods.count > 3 { foodSummary += "; +\(foods.count - 3) other names" }
        let sampleCounts = [intakes.filter(\.sample).count, outputs.filter(\.sample).count,
                            currentChanges.filter(\.sample).count, currentCounts.filter(\.sample).count,
                            options.includePhotos ? availablePhotos.filter(\.sample).count : 0]
        let samples = sampleCounts.reduce(0, +)
        return .init(generated: now, start: start, ending: calendar.startOfDay(for: options.ending), timezone: calendar.timeZone.identifier, nickname: options.includeNickname && !input.nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ReportContent.clean(input.nickname, limit: 45) : nil, ostomy: input.ostomy, system: input.system, days: days, foodSummary: foodSummary, flags: flags, flaggedEntries: outputs.filter { !$0.flags.isEmpty }.count, urgentEntries: outputs.filter { $0.flags.contains(where: \.urgent) }.count, changes: changes, stocks: stocks, photos: photos, includesPhotos: options.includePhotos, sampleRecords: samples)
    }
}
@MainActor enum ReportReader {
    static func read(profile: CareProfile, context: ModelContext) throws -> ReportInput {
        .init(nickname: profile.nickname, ostomy: profile.ostomyRaw, system: profile.systemRaw,
              intakes: try context.fetch(FetchDescriptor<IntakeEntry>()).map { .init(id: $0.id, at: $0.timestamp, kind: $0.kindRaw, name: $0.name, amount: $0.amount, unit: $0.unit, sample: $0.isSample) },
              outputs: try context.fetch(FetchDescriptor<OutputEntry>()).map { .init(id: $0.id, at: $0.timestamp, amount: $0.amountML, color: $0.colorRaw, flags: $0.flags.map { .init(id: $0.id, urgent: $0.severity == .urgent) }, sample: $0.isSample, emptyings: $0.emptyingCount) },
              changes: try context.fetch(FetchDescriptor<ApplianceChange>()).map { .init(id: $0.id, key: $0.key, at: $0.timestamp, recorded: $0.recordedAt, revision: $0.revision, sample: $0.isSample) },
              counts: try context.fetch(FetchDescriptor<SupplyCount>()).map { .init(id: $0.id, key: $0.supplyKey, at: $0.countedAt, recorded: $0.recordedAt, revision: $0.revision, count: $0.count, sample: $0.isSample) },
              supplies: try context.fetch(FetchDescriptor<SupplyItem>()).map { .init(key: $0.key, threshold: $0.lowThreshold) },
              photos: try context.fetch(FetchDescriptor<PhotoEntry>()).map { .init(id: $0.id, kind: $0.kindRaw, at: $0.timestamp, filename: $0.fileName, sample: $0.isSample, deleted: $0.pendingDeletion) })
    }
}
