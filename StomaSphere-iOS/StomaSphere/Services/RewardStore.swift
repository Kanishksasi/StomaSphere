import Foundation
import SwiftData

@MainActor final class RewardStore {
    static let shared = RewardStore(gate: .shared, samples: AppRuntime.isolatedDemo)
    private let gate: ParentGate
    private let save: (ModelContext) throws -> Void
    private let samples: Bool
    init(gate: ParentGate, samples: Bool = false, save: @escaping (ModelContext) throws -> Void = { try $0.save() }) { self.gate = gate; self.samples = samples; self.save = save }
    func settings(_ profile: UUID, context: ModelContext) throws -> RewardSettings? { try context.fetch(FetchDescriptor<RewardSettings>()).first { $0.profileID == profile } }
    func events(_ profile: UUID, context: ModelContext) throws -> [RewardEvent] {
        let rows = try context.fetch(FetchDescriptor<RewardEvent>()).filter { $0.profileID == profile }.sorted { $0.sequence < $1.sequence }
        guard rows.enumerated().allSatisfy({ $0.element.sequence == $0.offset + 1 }), Set(rows.map(\.key)).count == rows.count else { throw RewardError.invalidLedger }
        return rows
    }
    func balance(_ profile: UUID, context: ModelContext) throws -> Int { try RewardRules.balance(events(profile, context: context).map(\.delta)) }
    private func logs(_ context: ModelContext) throws -> [RewardLog] {
        let intake = try context.fetch(FetchDescriptor<IntakeEntry>()).map { RewardLog(id: $0.id, kind: $0.kindRaw, at: $0.timestamp, sample: $0.isSample) }
        let output = try context.fetch(FetchDescriptor<OutputEntry>()).map { RewardLog(id: $0.id, kind: "Output", at: $0.timestamp, sample: $0.isSample) }
        return intake + output
    }
    private func transaction(_ context: ModelContext, _ mutation: () throws -> Void) throws {
        do { try mutation(); try save(context) } catch { context.rollback(); throw (error as? RewardError) ?? RewardError.storage }
    }
    func setEnabled(_ enabled: Bool, profile: UUID, context: ModelContext, now: Date = Date()) throws {
        try gate.require(); guard now.timeIntervalSince1970.isFinite else { throw RewardError.storage }
        let current = try settings(profile, context: context)
        guard current?.enabled != enabled else { return }
        let baseline = try JSONEncoder().encode(logs(context).map(\.id))
        try transaction(context) {
            let row = current ?? RewardSettings(profileID: profile, at: now, excluded: baseline)
            if current == nil { context.insert(row) }
            row.enabled = enabled; row.enabledAt = now; row.excludedIDs = baseline
            if !enabled { row.timerID = nil; row.timerStart = nil; row.timerEnd = nil }
        }
    }
    @discardableResult func sync(_ profile: UUID, context: ModelContext, now: Date = Date(), calendar: Calendar = .current) throws -> Int {
        guard let settings = try settings(profile, context: context), settings.enabled else { return 0 }
        guard let excluded = try? JSONDecoder().decode([UUID].self, from: settings.excludedIDs) else { throw RewardError.invalidLedger }
        let history = try events(profile, context: context); _ = try RewardRules.balance(history.map(\.delta))
        let source = try logs(context)
        let credits = RewardRules.credits(profile: profile, logs: source, excluded: Set(excluded), usedSources: Set(history.compactMap(\.sourceID)), usedKeys: Set(history.map(\.key)), enabledAt: settings.enabledAt, now: now, calendar: calendar, samples: samples)
        let processed = Set(excluded).union(source.filter { $0.at <= now }.map(\.id))
        guard !credits.isEmpty || processed != Set(excluded) else { return 0 }
        try transaction(context) {
            for (i, credit) in credits.enumerated() { context.insert(RewardEvent(key: credit.key, profileID: profile, at: now, delta: 1, sequence: history.count + i + 1, title: credit.kind + " check-in", sourceID: credit.sourceID)) }
            settings.excludedIDs = try JSONEncoder().encode(processed.sorted { $0.uuidString < $1.uuidString })
        }
        return credits.count
    }
    func prize(profile: UUID, existing: RewardPrize? = nil, name: String, cost: Int, context: ModelContext) throws {
        try gate.require()
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard RewardRules.validPrize(name: clean, cost: cost), existing == nil || (existing?.profileID == profile && existing?.archived == false) else { throw RewardError.invalidPrize }
        let active = try context.fetch(FetchDescriptor<RewardPrize>()).filter { $0.profileID == profile && !$0.archived }
        guard existing != nil || active.count < RewardContent.maximumPrizes else { throw RewardError.invalidPrize }
        try transaction(context) { let row = existing ?? RewardPrize(profileID: profile, name: clean, cost: cost); if existing == nil { context.insert(row) }; row.name = clean; row.cost = cost }
    }
    func archive(_ prize: RewardPrize, context: ModelContext) throws { try gate.require(); try transaction(context) { prize.archived = true } }
    func redeem(_ prize: RewardPrize, context: ModelContext, now: Date = Date()) throws {
        try gate.require()
        guard try settings(prize.profileID, context: context)?.enabled == true else { throw RewardError.disabled }
        guard !prize.archived, RewardRules.validPrize(name: prize.name, cost: prize.cost) else { throw RewardError.invalidPrize }
        let history = try events(prize.profileID, context: context)
        guard try RewardRules.balance(history.map(\.delta)) >= prize.cost else { throw RewardError.insufficient }
        try transaction(context) { context.insert(RewardEvent(key: "redeem:" + UUID().uuidString, profileID: prize.profileID, at: now, delta: -prize.cost, sequence: history.count + 1, title: prize.name, prizeID: prize.id)) }
    }
    func startTimer(profile: UUID, minutes: Int, context: ModelContext, now: Date = Date()) throws {
        try gate.require(); let end = try RewardRules.deadline(minutes: minutes, now: now)
        guard let row = try settings(profile, context: context), row.enabled else { throw RewardError.disabled }
        try transaction(context) { row.timerMinutes = minutes; row.timerID = UUID(); row.timerStart = now; row.timerEnd = end }
    }
    func stopTimer(profile: UUID, context: ModelContext) throws {
        guard let row = try settings(profile, context: context) else { return }
        try transaction(context) { row.timerID = nil; row.timerStart = nil; row.timerEnd = nil }
    }
    static func seedDemo(profile: UUID, context: ModelContext, now: Date = Date()) throws {
        guard AppRuntime.isolatedDemo, try shared.settings(profile, context: context) == nil else { return }
        context.insert(RewardSettings(profileID: profile, at: now.addingTimeInterval(-8 * 86400), excluded: try JSONEncoder().encode([UUID]())))
        context.insert(RewardPrize(profileID: profile, name: "Choose a family game", cost: 5)); context.insert(RewardPrize(profileID: profile, name: "Pick a bedtime story", cost: 3))
        try context.save(); try shared.sync(profile, context: context, now: now)
    }
}
