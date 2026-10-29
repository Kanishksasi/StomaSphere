import Foundation

enum RewardContent {
    static let source = ContentSource(id: "phase6-brief", title: "Phase 6 optional rewards requirements", url: nil, review: "Motivational choices; needs caregiver and clinician review")
    static let earningNote = "One token for the first food, fluid and output check-in each day, from when rewards are enabled. Up to three a day. Extra entries, photos and appliance changes do not earn tokens."
    static let kindness = "Log what really happened. Correcting or deleting a log never takes away an earned token. No streaks, penalties or health scores."
    static let pinNote = "A local parent gate, not a lock for medical records. Use a different PIN from your device passcode. Forgotten PINs cannot be recovered here; care logging stays available."
    static let timerNote = "A reminder for play time. It does not block games or other apps. A parent starts each session; anyone can stop it."
    static let pinLength = 6
    static let pinRounds: UInt32 = 100_000
    static let pinAttempts = 5
    static let cooldown: TimeInterval = 300
    static let parentSession: TimeInterval = 300
    static let timerRange = 1...60
    static let defaultMinutes = 10
    static let prizeCosts = 1...1000
    static let maximumPrizes = 20
}
enum RewardError: LocalizedError {
    case invalidPIN, mismatch, locked, unauthorized, secureStorage, configured, invalidPrize, insufficient, invalidLedger, disabled, storage, invalidTimer
    var errorDescription: String? {
        switch self {
        case .invalidPIN: return "Choose exactly six digits, then enter the same PIN again."
        case .mismatch: return "That PIN did not match."
        case .locked: return "Parent access is cooling down. Wait five minutes after the last failed attempt."
        case .unauthorized: return "Unlock parent controls again to make this change."
        case .secureStorage: return "Secure parent settings could not be read or saved. Unlock your device and retry. Parent changes are blocked."
        case .configured: return "A parent PIN is already set. Unlock with that PIN first."
        case .invalidPrize: return "Use a prize name of 1–60 characters and a cost of 1–1,000 tokens. Keep at most 20 active prizes."
        case .insufficient: return "There are not enough tokens for this prize yet."
        case .invalidLedger: return "Reward history needs attention. No tokens were changed; care logging still works."
        case .disabled: return "A parent can enable rewards. Care logging works either way."
        case .storage: return "Rewards could not be saved. Your care entries are kept. Try again."
        case .invalidTimer: return "Choose a play timer from 1 to 60 minutes."
        }
    }
}
struct RewardLog: Equatable {
    let id: UUID; let kind: String; let at: Date; let sample: Bool
}
struct RewardCredit: Equatable {
    let key: String; let sourceID: UUID; let kind: String
}
enum RewardRules {
    static let kinds = ["Food", "Fluid", "Output"]
    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.era, .year, .month, .day], from: date)
        return "\(c.era ?? 1)-\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
    static func credits(profile: UUID, logs: [RewardLog], excluded: Set<UUID>, usedSources: Set<UUID>, usedKeys: Set<String>, enabledAt: Date, now: Date, calendar: Calendar = .current, samples: Bool = false) -> [RewardCredit] {
        guard now.timeIntervalSince1970.isFinite, enabledAt.timeIntervalSince1970.isFinite else { return [] }
        var sources = usedSources, keys = usedKeys
        var result: [RewardCredit] = []
        let ordered = logs.sorted { $0.at == $1.at ? $0.id.uuidString < $1.id.uuidString : $0.at < $1.at }
        for log in ordered where kinds.contains(log.kind) && log.at >= enabledAt && log.at <= now && (samples || !log.sample) && !excluded.contains(log.id) && !sources.contains(log.id) {
            let key = "earn:\(profile):\(dayKey(log.at, calendar: calendar)):\(log.kind)"
            if keys.insert(key).inserted { sources.insert(log.id); result.append(.init(key: key, sourceID: log.id, kind: log.kind)) }
        }
        return result
    }
    static func balance(_ deltas: [Int]) throws -> Int {
        var result = 0
        for delta in deltas {
            guard delta == 1 || (-1000 ... -1).contains(delta) else { throw RewardError.invalidLedger }
            let (next, overflow) = result.addingReportingOverflow(delta)
            guard !overflow, next >= 0 else { throw RewardError.invalidLedger }
            result = next
        }
        return result
    }
    static func validPrize(name: String, cost: Int) -> Bool {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !value.isEmpty && value.count <= 60 && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) && RewardContent.prizeCosts.contains(cost)
    }
    static func deadline(minutes: Int, now: Date) throws -> Date {
        guard RewardContent.timerRange.contains(minutes), now.timeIntervalSince1970.isFinite else { throw RewardError.invalidTimer }
        return now.addingTimeInterval(Double(minutes) * 60)
    }
    static func remaining(start: Date?, end: Date?, now: Date) -> Int {
        guard let start, let end, start <= now, end > now, end.timeIntervalSince(start) <= 3600, end > start else { return 0 }
        return Int(ceil(end.timeIntervalSince(now)))
    }
}
