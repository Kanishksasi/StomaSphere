import Foundation

enum CareNoticeKind: Equatable { case change, reorder }
struct CareNotice: Equatable {
    let id: String
    let key: String
    let kind: CareNoticeKind
    let due: Date
    let alreadyScheduled: Bool
    var episode: UUID?
}
struct CareNoticeDiff: Equatable {
    let cancelPending: Set<String>
    let removeDelivered: Set<String>
    let add: [CareNotice]
}
enum CareNotificationPlanner {
    static let prefix = "stomasphere.care."
    static func changeID(key: String, due: Date) -> String { prefix + "change." + key + "." + String(Int64((due.timeIntervalSince1970 * 1000).rounded())) }
    static func reorderID(key: String, episode: UUID) -> String { prefix + "reorder." + key + "." + episode.uuidString }
    static func diff(desired: [CareNotice], pending: Set<String>, delivered: Set<String>, allowed: Bool) -> CareNoticeDiff {
        let wanted = allowed ? Set(desired.map(\.id)) : []
        let add = allowed ? desired.filter { !$0.alreadyScheduled && !pending.contains($0.id) && !delivered.contains($0.id) } : []
        return .init(cancelPending: Set(pending.filter { $0.hasPrefix(prefix) }).subtracting(wanted), removeDelivered: Set(delivered.filter { $0.hasPrefix(prefix) }).subtracting(wanted), add: add)
    }
    static func deliveryDate(due: Date, now: Date) -> Date { max(due, now.addingTimeInterval(ApplianceContent.notificationDelay)) }
}
