import XCTest
import SwiftData
@testable import StomaSphere

final class CareCalendarTests: XCTestCase {
    func testWeekKeysUseMondayAcrossYearAndTimeZoneChanges() throws {
        let chicago = CareCalendarDates.calendar(timeZone: try XCTUnwrap(TimeZone(identifier: "America/Chicago")))
        let tokyo = CareCalendarDates.calendar(timeZone: try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo")))
        for calendar in [chicago, tokyo] {
            let sunday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 3, hour: 12)))
            let monday = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: sunday))
            XCTAssertEqual(CareGoalPeriod.week.key(containing: sunday, calendar: calendar), 20261228)
            XCTAssertEqual(CareGoalPeriod.week.key(containing: monday, calendar: calendar), 20270104)
            XCTAssertEqual(CareGoalPeriod.month.key(containing: sunday, calendar: calendar), 20270101)
        }
    }

    func testCalendarDaysCoverWholeMonthAcrossDaylightSaving() throws {
        let calendar = CareCalendarDates.calendar(timeZone: try XCTUnwrap(TimeZone(identifier: "America/Chicago")))
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        let month = try XCTUnwrap(calendar.dateInterval(of: .month, for: day))
        let days = CareCalendarDates.days(in: month, calendar: calendar)
        XCTAssertEqual(days.map { calendar.component(.day, from: $0) }, Array(1...31))
        XCTAssertTrue(days.allSatisfy { calendar.isDate($0, equalTo: calendar.startOfDay(for: $0), toGranularity: .second) })
        XCTAssertEqual(days[8].timeIntervalSince(days[7]), 23 * 3600)
    }

    @MainActor func testExistingStoreUpgradesAndKeepsGoalsAcrossReopen() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Care.store")
        let previous = Schema([
            CareProfile.self, IntakeEntry.self, OutputEntry.self, CarePreferences.self,
            ApplianceSchedule.self, ApplianceChange.self, SupplyItem.self, SupplyCount.self,
            PhotoEntry.self, OutputPhoto.self, AIConsent.self, GuidanceRecord.self,
            RewardSettings.self, RewardPrize.self, RewardEvent.self
        ])
        let schema = CareSchema.schema
        let profileID: UUID

        do {
            let container = try ModelContainer(for: previous, configurations: ModelConfiguration(schema: previous, url: url, cloudKitDatabase: .none))
            let profile = CareProfile(completed: true)
            profileID = profile.id
            let context = container.mainContext
            context.insert(profile)
            context.insert(IntakeEntry(kind: .food, name: "Stored entry", amount: 1, unit: "serving"))
            try context.save()
        }
        do {
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let context = container.mainContext
            XCTAssertEqual(try context.fetch(FetchDescriptor<IntakeEntry>()).first?.name, "Stored entry")
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<CareGoal>()), 0)
            let goal = CareGoal(profileID: profileID, period: .week, periodKey: 20261116, title: "Call care team")
            context.insert(goal)
            goal.completed = true
            try context.save()
        }
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let goals = try container.mainContext.fetch(FetchDescriptor<CareGoal>())
        XCTAssertEqual(goals.count, 1)
        XCTAssertEqual(goals.first?.profileID, profileID)
        XCTAssertEqual(goals.first?.periodKey, 20261116)
        XCTAssertEqual(goals.first?.title, "Call care team")
        XCTAssertEqual(goals.first?.completed, true)
    }
}
