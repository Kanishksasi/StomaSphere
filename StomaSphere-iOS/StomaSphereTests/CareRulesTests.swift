import AppIntents
import XCTest
import SwiftData
@testable import StomaSphere

final class CareRulesTests: XCTestCase {
    func testRequestedReferenceRanges() {
        let i = ClinicalContent.outputReference(for: .ileostomy)
        XCTAssertEqual(i.lower, 600); XCTAssertEqual(i.upper, 1200)
        let c = ClinicalContent.outputReference(for: .colostomy)
        XCTAssertEqual(c.lower, 200); XCTAssertEqual(c.upper, 900)
    }
    func testPersonalRangeOverridesUnvalidatedReference() {
        XCTAssertEqual(CareRules.outputRange(type: .ileostomy, lower: 120, upper: 400), OutputRange(lower: 120, upper: 400, personalized: true))
        XCTAssertFalse(CareRules.outputRange(type: .ileostomy, lower: 500, upper: 100).personalized)
        XCTAssertTrue(CareRules.validPersonalRange(lower: nil, upper: nil))
        for pair: (Double?, Double?) in [(1, nil), (nil, 1), (-1, 5), (5, 5), (.nan, 5), (1, .infinity), (1, 100_001)] { XCTAssertFalse(CareRules.validPersonalRange(lower: pair.0, upper: pair.1)) }
    }
    func testBrownAndGreenAloneDoNotFlagOrDeclareHealth() {
        for color in [OutputColor.lightBrown, .darkBrown, .green] {
            XCTAssertTrue(CareRules.flags(for: .init(color: color)).isEmpty)
            XCTAssertTrue(CareRules.flags(for: .init(color: color, persistent: true)).isEmpty)
        }
        XCTAssertTrue(ClinicalContent.ordinaryObservation.contains("cannot confirm"))
    }
    func testYellowRequiresCaregiverReportedPersistence() {
        XCTAssertTrue(CareRules.flags(for: .init(color: .yellow)).isEmpty)
        XCTAssertEqual(CareRules.flags(for: .init(color: .yellow, persistent: true)).count, 1)
    }
    func testRedRequiresNewBloodAppearance() {
        XCTAssertTrue(CareRules.flags(for: .init(color: .red)).isEmpty)
        XCTAssertEqual(CareRules.flags(for: .init(color: .red, newBloodAppearance: true)).count, 1)
    }
    func testBlackAlwaysFlagsForReview() {
        let flag = CareRules.flags(for: .init(color: .black)).first
        XCTAssertEqual(flag?.severity, .review)
        XCTAssertEqual(flag?.content.source.id, "project-brief")
    }
    func testPaleRequiresPersistenceOrOtherConcern() {
        XCTAssertTrue(CareRules.flags(for: .init(color: .pale)).isEmpty)
        XCTAssertEqual(CareRules.flags(for: .init(color: .pale, persistent: true)).count, 1)
        XCTAssertEqual(CareRules.flags(for: .init(color: .pale, otherStomaConcern: true)).count, 1)
    }
    func testForcedFlowProminentlyFlags() {
        let result = CareRules.flags(for: .init(color: .green, flow: .forced))
        XCTAssertEqual(result.map(\.id), ["forced"])
    }
    func testPossibleBlockageCombinations() {
        for symptoms in [(true, false, false), (false, true, false), (false, false, true), (true, true, true)] {
            let o = OutputObservation(crampsOrPain: symptoms.0, nausea: symptoms.1, severePainOrVomiting: symptoms.2, stoppedOutput: true)
            XCTAssertTrue(CareRules.flags(for: o).contains { $0.id == "blockage" && $0.severity == .urgent })
        }
        XCTAssertEqual(CareRules.flags(for: .init(stoppedOutput: true)).first?.id, "stopped")
        XCTAssertFalse(CareRules.flags(for: .init(crampsOrPain: true)).contains { $0.id == "blockage" })
    }
    func testUrgentSymptomsOverrideOrdinaryColorAndSortFirst() {
        for color in OutputColor.allCases {
            let flags = CareRules.flags(for: .init(color: color, flow: .forced, heavyBleeding: true))
            XCTAssertEqual(flags.first?.severity, .urgent)
        }
        XCTAssertEqual(CareRules.flags(for: .init(severePainOrVomiting: true)).first?.severity, .urgent)
    }
    func testIsolatedPainAndNauseaPromptProviderAdviceWithoutBlockageClaim() {
        for o in [OutputObservation(crampsOrPain: true), OutputObservation(nausea: true)] {
            XCTAssertEqual(CareRules.flags(for: o).map(\.id), ["symptoms"])
            XCTAssertEqual(CareRules.flags(for: o).first?.severity, .review)
        }
    }
    func testAmountsAndFluidConversion() {
        XCTAssertFalse(CareRules.validAmount(0, output: false)); XCTAssertTrue(CareRules.validAmount(0, output: true))
        for value in [-1, Double.nan, .infinity, 100_001] { XCTAssertFalse(CareRules.validAmount(value, output: true)) }
        XCTAssertTrue(CareRules.validAmount(0.1, output: false))
        XCTAssertEqual(CareRules.milliliters(amount: 8, unit: "US fl oz"), 236.5882365, accuracy: 0.0001)
        XCTAssertEqual(CareRules.milliliters(amount: 100, unit: "mL"), 100)
    }
    func testDailyBoundariesMissingDayAndExplicitZero() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-27T00:00:00Z"))
        let entries: [(Date, Double)] = [(start.addingTimeInterval(-1), 70), (start, 0), (start.addingTimeInterval(3600), 20), (start.addingTimeInterval(86400), 99)]
        let days = CareRules.dailyOutput(entries, ending: start, days: 3, calendar: calendar)
        XCTAssertEqual(days.map(\.count), [0, 1, 2]); XCTAssertEqual(days.map(\.total), [0, 70, 20])
        XCTAssertTrue(CareRules.dailyOutput(entries, ending: start, days: 0).isEmpty)
        XCTAssertTrue(CareRules.dailyOutput(entries, ending: start, days: 367).isEmpty)
    }
    func testDSTCalendarAggregation() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let components = DateComponents(year: 2026, month: 11, day: 1, hour: 12)
        let day = try XCTUnwrap(calendar.date(from: components)); let start = calendar.startOfDay(for: day)
        let lastHour = start.addingTimeInterval(24 * 3600)
        XCTAssertEqual(CareRules.dailyOutput([(lastHour, 25)], ending: day, days: 1, calendar: calendar).first?.total, 25)
    }
    func testReminderTimeValidationAndDeduplication() throws {
        XCTAssertNil(ReminderTime(hour: 24, minute: 0)); XCTAssertNil(ReminderTime(hour: 0, minute: 60)); XCTAssertNil(ReminderTime(hour: -1, minute: 0))
        let a = try XCTUnwrap(ReminderTime(hour: 9, minute: 30)); let b = try XCTUnwrap(ReminderTime(hour: 8, minute: 0))
        XCTAssertEqual(CareRules.normalizedReminders([a, b, a]), [b, a])
        XCTAssertEqual(ReminderPlanner.plans(enabled: true, times: [a, b, a]).count, 2)
        XCTAssertTrue(ReminderPlanner.plans(enabled: false, times: [a]).isEmpty)
        XCTAssertEqual(ReminderPlanner.plans(enabled: true, times: [a]).first?.identifier, "stomasphere.log.570")
    }
    func testEveryReferenceHasSourceAndReviewState() {
        for food in ClinicalContent.foods { XCTAssertFalse(food.source.title.isEmpty); XCTAssertTrue(food.reviewLabel.contains("Placeholder")) }
        for color in OutputColor.allCases { XCTAssertNotNil(ClinicalContent.colors[color]?.source); XCTAssertFalse(ClinicalContent.colors[color]?.detail.isEmpty ?? true) }
    }
    @MainActor func testSwiftDataSavesEditsAndDeletes() throws {
        let schema = Schema([CareProfile.self, IntakeEntry.self, OutputEntry.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(container)
        context.insert(CareProfile(nickname: "Sample", completed: true))
        let intake = IntakeEntry(kind: .fluid, name: "Water", amount: 8, unit: "US fl oz")
        context.insert(intake); context.insert(OutputEntry(amountML: 100, observation: .init(color: .red, newBloodAppearance: true)))
        try context.save()
        let fresh = ModelContext(container)
        XCTAssertEqual(try fresh.fetch(FetchDescriptor<CareProfile>()).first?.nickname, "Sample")
        let saved = try XCTUnwrap(fresh.fetch(FetchDescriptor<IntakeEntry>()).first)
        XCTAssertEqual(saved.fluidML, 236.5882365, accuracy: 0.0001)
        saved.amount = 4; try fresh.save()
        XCTAssertEqual(try ModelContext(container).fetch(FetchDescriptor<IntakeEntry>()).first?.amount, 4)
        XCTAssertEqual(try fresh.fetch(FetchDescriptor<OutputEntry>()).first?.flags.count, 1)
        fresh.delete(saved); try fresh.save()
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<IntakeEntry>()), 0)
    }
    @MainActor func testLocalDiskStoreReopensWithSavedEntries() throws {
        let schema = Schema([CareProfile.self, IntakeEntry.self, OutputEntry.self])
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Care.store")
        do {
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let context = ModelContext(container)
            context.insert(CareProfile(nickname: "Fictional", completed: true))
            context.insert(OutputEntry(amountML: 125, observation: .init(color: .green)))
            try context.save()
        }
        let reopened = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let fresh = ModelContext(reopened)
        XCTAssertEqual(try fresh.fetch(FetchDescriptor<CareProfile>()).first?.nickname, "Fictional")
        XCTAssertEqual(try fresh.fetch(FetchDescriptor<OutputEntry>()).first?.amountML, 125)
    }
    @MainActor func testDemoUsesOnlyLabeledSamples() throws {
        let schema = Schema([CareProfile.self, IntakeEntry.self, OutputEntry.self])
        let c = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(c); DemoData.insert(into: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<IntakeEntry>()), 14)
        XCTAssertTrue(try context.fetch(FetchDescriptor<IntakeEntry>()).allSatisfy(\.isSample))
        XCTAssertTrue(try context.fetch(FetchDescriptor<OutputEntry>()).allSatisfy(\.isSample))
    }
}
