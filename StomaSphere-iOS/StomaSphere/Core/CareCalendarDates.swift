import Foundation

enum CareCalendarDates {
    static func calendar(timeZone: TimeZone = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = locale
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    static func days(in month: DateInterval, calendar: Calendar) -> [Date] {
        guard let range = calendar.range(of: .day, in: .month, for: month.start) else { return [] }
        return range.compactMap { calendar.date(byAdding: .day, value: $0 - range.lowerBound, to: month.start) }
    }
}
