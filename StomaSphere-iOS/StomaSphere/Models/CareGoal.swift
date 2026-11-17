import Foundation
import SwiftData

enum CareGoalPeriod: String, CaseIterable, Identifiable {
    case week = "Weekly"
    case month = "Monthly"

    var id: Self { self }
    var component: Calendar.Component { self == .week ? .weekOfYear : .month }

    func start(containing date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: component, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    func key(containing date: Date, calendar: Calendar) -> Int {
        // Keep the chosen civil date stable when the user changes time zones.
        let parts = calendar.dateComponents([.year, .month, .day], from: start(containing: date, calendar: calendar))
        return (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }
}

@Model final class CareGoal {
    static let titleLimit = 120

    @Attribute(.unique) var id: UUID
    var profileID: UUID
    var periodRaw: String
    var periodKey: Int
    var title: String
    var completed: Bool
    var createdAt: Date

    init(profileID: UUID, period: CareGoalPeriod, periodKey: Int, title: String) {
        id = UUID()
        self.profileID = profileID
        periodRaw = period.rawValue
        self.periodKey = periodKey
        self.title = title
        completed = false
        createdAt = Date()
    }
}
