import XCTest
import SwiftData
import PDFKit
@testable import StomaSphere

enum ReportFixture {
    static let now = ISO8601DateFormatter().date(from: "2026-10-28T17:00:00Z")!
    static var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Chicago")!; return c }
    static var empty: ReportInput { .init(nickname: "PRIVATE_PATIENT_NAME", ostomy: "Ileostomy", system: "Two-piece", intakes: [], outputs: [], changes: [], counts: [], supplies: [], photos: []) }
    static var options: ReportOptions { .init(days: 7, ending: now, includePhotos: false, includeNickname: false, includeSamples: false) }
    static func snapshot(_ input: ReportInput, options: ReportOptions = options) throws -> ReportSnapshot { try ReportRules.build(input, options: options, now: now, calendar: calendar) }
    static func intake(at: Date = now, amount: Double = 1, kind: String = "Food", unit: String = "serving", sample: Bool = false, name: String = "Rice") -> ReportIntake { .init(id: UUID(), at: at, kind: kind, name: name, amount: amount, unit: unit, sample: sample) }
    static func output(at: Date = now, amount: Double = 100, flags: [ReportFlag] = [], sample: Bool = false) -> ReportOutput { .init(id: UUID(), at: at, amount: amount, color: "Yellow", flags: flags, sample: sample) }
    static func photo(at: Date = now, kind: PhotoKind = .stoma, sample: Bool = false, deleted: Bool = false) -> ReportPhoto { .init(id: UUID(), kind: kind.rawValue, at: at, filename: UUID().uuidString + ".jpg", sample: sample, deleted: deleted) }
}
final class ReportRuleTests: XCTestCase {
    func testDefaultPrivacyAndEmptyDaysAreMissingNotExplicitZero() throws {
        let report = try ReportFixture.snapshot(ReportFixture.empty)
        XCTAssertNil(report.nickname); XCTAssertFalse(report.includesPhotos); XCTAssertEqual(report.days.count, 7)
        XCTAssertTrue(report.days.allSatisfy { $0.outputEntries == 0 && $0.fluidEntries == 0 }); XCTAssertTrue(report.photos.allSatisfy { $0.selected.isEmpty })
        XCTAssertEqual(report.foodSummary, "No food entries in this period.")
    }
    func testRangeBoundariesFutureEntriesAndDSTCalendarDays() throws {
        var input = ReportFixture.empty; let now = ReportFixture.now
        let start = ReportFixture.calendar.date(byAdding: .day, value: -6, to: ReportFixture.calendar.startOfDay(for: now))!
        input.outputs = [ReportFixture.output(at: start), ReportFixture.output(at: start.addingTimeInterval(-1)), ReportFixture.output(at: now), ReportFixture.output(at: now.addingTimeInterval(1))]
        XCTAssertEqual(try ReportFixture.snapshot(input).days.reduce(0) { $0 + $1.outputEntries }, 2)
        let end = ISO8601DateFormatter().date(from: "2026-11-04T17:00:00Z")!
        let report = try ReportRules.build(ReportFixture.empty, options: .init(days: 7, ending: end), now: end, calendar: ReportFixture.calendar)
        XCTAssertEqual(report.days.count, 7); XCTAssertTrue(report.days.allSatisfy { ReportFixture.calendar.component(.hour, from: $0.date) == 0 })
        XCTAssertEqual(report.days[4].date.timeIntervalSince(report.days[3].date), 90_000)
    }
    func testRejectsInvalidRangeAndIncludedInvalidAmountsOrKinds() throws {
        for options in [ReportOptions(days: 30, ending: ReportFixture.now), ReportOptions(ending: ReportFixture.now.addingTimeInterval(86_400)), ReportOptions(ending: Date(timeIntervalSince1970: .nan))] { XCTAssertThrowsError(try ReportFixture.snapshot(ReportFixture.empty, options: options)) }
        for entry in [ReportFixture.intake(amount: -1), ReportFixture.intake(amount: .nan), ReportFixture.intake(kind: "Unknown"), ReportFixture.intake(kind: "Fluid", unit: "bucket"), ReportFixture.intake(amount: 100000, kind: "Fluid", unit: "US fl oz")] {
            var input = ReportFixture.empty; input.intakes = [entry]; XCTAssertThrowsError(try ReportFixture.snapshot(input))
        }
        var input = ReportFixture.empty; input.outputs = [ReportFixture.output(flags: [.init(id: "unmapped-rule", urgent: true)])]
        XCTAssertThrowsError(try ReportFixture.snapshot(input))
    }
    func testFluidConversionFoodQuantitiesAndRecordedZeroStayDistinct() throws {
        var input = ReportFixture.empty
        input.intakes = [ReportFixture.intake(amount: 100, kind: "Fluid", unit: "mL"), ReportFixture.intake(amount: 1, kind: "Fluid", unit: "US fl oz"), ReportFixture.intake(amount: 50, unit: "g"), ReportFixture.intake(amount: 2, unit: "piece")]
        input.outputs = [ReportFixture.output(amount: 0)]
        let report = try ReportFixture.snapshot(input)
        XCTAssertEqual(report.fluids, 129.5735295625, accuracy: 0.000001); XCTAssertEqual(report.foods, 2)
        XCTAssertEqual(report.days.last?.outputEntries, 1); XCTAssertEqual(report.output, 0); XCTAssertEqual(report.days.first?.outputEntries, 0)
    }
    func testSamplesAreFilteredFromEveryDatasetAndCanBeIncludedExplicitly() throws {
        var input = ReportFixture.empty; let key = ApplianceRules.key(.twoPiece, .wafer)
        input.intakes = [ReportFixture.intake(sample: true)]; input.outputs = [ReportFixture.output(sample: true)]
        input.changes = [.init(id: UUID(), key: key, at: ReportFixture.now, recorded: ReportFixture.now, revision: 0, sample: true)]
        input.counts = [.init(id: UUID(), key: key, at: ReportFixture.now.addingTimeInterval(-10), recorded: ReportFixture.now, revision: 0, count: 5, sample: true)]
        input.photos = [ReportFixture.photo(sample: true)]
        let excluded = try ReportFixture.snapshot(input)
        XCTAssertEqual(excluded.foods, 0); XCTAssertEqual(excluded.output, 0); XCTAssertTrue(excluded.changes.isEmpty); XCTAssertNil(excluded.stocks.first?.count); XCTAssertEqual(excluded.photos.first?.total, 0)
        var options = ReportFixture.options; options.includeSamples = true; options.includePhotos = true
        let included = try ReportFixture.snapshot(input, options: options)
        XCTAssertEqual(included.foods, 1); XCTAssertEqual(included.stocks.first?.count, 4); XCTAssertEqual(included.photos.first?.selected.count, 1); XCTAssertGreaterThan(included.sampleRecords, 0)
    }
    func testFlagsAggregateAllTypesAndCountUrgentEntriesOnlyOnce() throws {
        var input = ReportFixture.empty
        let all = ReportContent.flagNames.keys.sorted().map { ReportFlag(id: $0, urgent: $0 == "blockage" || $0 == "urgent-symptoms") }
        input.outputs = [ReportFixture.output(flags: all), ReportFixture.output(flags: [.init(id: "blockage", urgent: true)])]
        let report = try ReportFixture.snapshot(input)
        XCTAssertEqual(report.flags.count, 9); XCTAssertEqual(report.flaggedEntries, 2); XCTAssertEqual(report.urgentEntries, 2)
        XCTAssertEqual(report.flags.first?.id, "blockage"); XCTAssertEqual(report.flags.first?.count, 2)
    }
    func testCurrentStockUsesFullLedgerEvenWhenReportPeriodEndsEarlier() throws {
        var input = ReportFixture.empty; let key = ApplianceRules.key(.twoPiece, .pouch)
        input.counts = [.init(id: UUID(), key: key, at: ReportFixture.now.addingTimeInterval(-100), recorded: ReportFixture.now, revision: 0, count: 7, sample: false)]
        input.changes = [.init(id: UUID(), key: key, at: ReportFixture.now, recorded: ReportFixture.now, revision: 0, sample: false)]
        input.supplies = [.init(key: key, threshold: 6)]
        var options = ReportFixture.options; options.ending = ReportFixture.now.addingTimeInterval(-86_400)
        let report = try ReportFixture.snapshot(input, options: options)
        XCTAssertTrue(report.changes.isEmpty); XCTAssertEqual(report.stocks.last?.count, 6); XCTAssertEqual(report.stocks.last?.threshold, 6)
    }
    func testChangesGroupEverySystemWithoutMixingComponents() throws {
        var input = ReportFixture.empty
        input.changes = ApplianceContent.rules.map { .init(id: UUID(), key: $0.id, at: ReportFixture.now, recorded: ReportFixture.now, revision: 0, sample: false) }
        XCTAssertEqual(try ReportFixture.snapshot(input).changes.count, 4)
    }
    func testHistoricSampleSupplyConsumptionStillLabelsReportAndInvalidThresholdFails() throws {
        var input = ReportFixture.empty; let key = ApplianceRules.key(.twoPiece, .wafer)
        input.counts = [.init(id: UUID(), key: key, at: ReportFixture.now.addingTimeInterval(-86400 * 20), recorded: ReportFixture.now, revision: 0, count: 8, sample: false)]
        input.changes = [.init(id: UUID(), key: key, at: ReportFixture.now.addingTimeInterval(-86400 * 10), recorded: ReportFixture.now, revision: 0, sample: true)]
        var options = ReportFixture.options; options.includeSamples = true
        let report = try ReportFixture.snapshot(input, options: options)
        XCTAssertTrue(report.changes.isEmpty); XCTAssertEqual(report.stocks.first?.count, 7); XCTAssertGreaterThan(report.sampleRecords, 0)
        input.supplies = [.init(key: key, threshold: -1)]
        XCTAssertThrowsError(try ReportFixture.snapshot(input, options: options))
    }
    func testPhotosChooseFirstAndLatestWithinEachTypeExcludeDeletedAndOutOfRange() throws {
        var input = ReportFixture.empty; let now = ReportFixture.now
        let old = ReportFixture.photo(at: now.addingTimeInterval(-100)), middle = ReportFixture.photo(at: now.addingTimeInterval(-50)), latest = ReportFixture.photo()
        input.photos = [middle, latest, old, ReportFixture.photo(deleted: true), ReportFixture.photo(at: now.addingTimeInterval(-86400 * 8)), ReportFixture.photo(kind: .skin)]
        var options = ReportFixture.options; options.includePhotos = true
        let report = try ReportFixture.snapshot(input, options: options)
        XCTAssertEqual(report.photos[0].total, 3); XCTAssertEqual(report.photos[0].selected.map(\.id), [old.id, latest.id]); XCTAssertEqual(report.photos[1].selected.count, 1)
    }
    func testFoodNamesAreBoundedWithoutMergingDistinctLongNames() throws {
        var input = ReportFixture.empty; let prefix = String(repeating: "W", count: 100)
        input.intakes = (0..<5).map { ReportFixture.intake(name: prefix + String($0)) }
        let report = try ReportFixture.snapshot(input)
        XCTAssertTrue(report.foodSummary.contains("+2 other names")); XCTAssertLessThan(report.foodSummary.count, 110)
        XCTAssertEqual(ReportContent.clean("Rice\nBean\tSoup\u{202E}"), "Rice Bean Soup")
    }
    func testFingerprintIsOrderIndependentAndDetectsNewFutureRows() throws {
        var input = ReportFixture.empty; input.intakes = [ReportFixture.intake(), ReportFixture.intake(name: "Banana")]
        let first = try input.fingerprint(); input.intakes.reverse(); XCTAssertEqual(try input.fingerprint(), first)
        input.outputs.append(ReportFixture.output(at: ReportFixture.now.addingTimeInterval(1))); XCTAssertNotEqual(try input.fingerprint(), first)
    }
}

@MainActor final class ReportPDFTests: XCTestCase {
    private func inspect(_ data: Data) throws -> String {
        let document = try XCTUnwrap(PDFDocument(data: data)); XCTAssertEqual(document.pageCount, 1)
        let page = try XCTUnwrap(document.page(at: 0)); XCTAssertEqual(page.bounds(for: .mediaBox), ReportRenderer.page)
        return try XCTUnwrap(page.string)
    }
    private func attach(_ data: Data, name: String) { let a = XCTAttachment(data: data, uniformTypeIdentifier: "com.adobe.pdf"); a.name = name; a.lifetime = .keepAlways; add(a) }
    func testEmptyPDFPrivacyAndPageGeometry() throws {
        let data = try ReportRenderer.render(ReportFixture.snapshot(ReportFixture.empty)), text = try inspect(data)
        XCTAssertTrue(text.contains("No entries")); XCTAssertTrue(text.contains("Photos excluded")); XCTAssertFalse(text.contains("PRIVATE_PATIENT_NAME"))
        let attrs = try XCTUnwrap(PDFDocument(data: data)?.documentAttributes)
        XCTAssertFalse(String(describing: attrs).contains("PRIVATE_PATIENT_NAME")); attach(data, name: "Report-empty.pdf")
    }
    func testDenseFourteenDayReportContainsAllFlagsAndOmissionLabels() throws {
        var input = ReportFixture.empty; var options = ReportFixture.options; options.days = 14; options.includePhotos = true; options.includeNickname = true
        let fluids = (0..<30).map { _ in ReportFixture.intake(amount: 100000, kind: "Fluid", unit: "mL") }
        let foods = (0..<8).map { ReportFixture.intake(name: String(repeating: "W", count: 100) + String($0)) }
        let flags = ReportContent.flagNames.keys.map { ReportFlag(id: $0, urgent: $0 == "blockage" || $0 == "urgent-symptoms") }
        input.intakes = fluids + foods; input.outputs = [ReportFixture.output(flags: flags)]
        input.changes = ApplianceContent.rules.map { ReportChange(id: UUID(), key: $0.id, at: ReportFixture.now, recorded: ReportFixture.now, revision: 0, sample: false) }
        input.photos = (0..<5).flatMap { i -> [ReportPhoto] in
            let at = ReportFixture.now.addingTimeInterval(-Double(i) * 3600)
            return [ReportFixture.photo(at: at), ReportFixture.photo(at: at, kind: .skin)]
        }
        input = ReportInput(nickname: String(repeating: "W", count: 200), ostomy: input.ostomy, system: input.system, intakes: input.intakes, outputs: input.outputs, changes: input.changes, counts: [], supplies: [], photos: input.photos)
        let snapshot = try ReportFixture.snapshot(input, options: options)
        let data = try ReportRenderer.render(snapshot), text = try inspect(data)
        XCTAssertTrue(text.contains("2 of 5")); XCTAssertTrue(text.contains("Photo unavailable")); XCTAssertTrue(text.contains("+5 other names"))
        for title in ReportContent.flagNames.values { XCTAssertTrue(text.contains(title), "Missing flag \(title)") }
        attach(data, name: "Report-dense.pdf")
    }
    func testDemoPDFContainsFittedImagesAndSampleLabel() throws {
        var input = ReportFixture.empty; var options = ReportFixture.options; options.includeSamples = true; options.includePhotos = true
        for i in 0..<7 {
            let at = ReportFixture.calendar.date(byAdding: .day, value: -i, to: ReportFixture.now)!
            input.intakes += [ReportFixture.intake(at: at, amount: 500 + Double(i) * 60, kind: "Fluid", unit: "mL", sample: true), ReportFixture.intake(at: at, sample: true, name: i % 2 == 0 ? "Toast & banana" : "Rice")]
            if i != 2 { input.outputs.append(ReportFixture.output(at: at, amount: i == 4 ? 0 : 320 + Double(i) * 20, flags: i == 1 ? [.init(id: "forced", urgent: false)] : [], sample: true)) }
        }
        for kind in PhotoKind.allCases { input.photos += [ReportFixture.photo(at: ReportFixture.now.addingTimeInterval(-3 * 86400), kind: kind, sample: true), ReportFixture.photo(kind: kind, sample: true)] }
        let key = ApplianceRules.key(.twoPiece, .pouch)
        let wafer = ApplianceRules.key(.twoPiece, .wafer)
        let counted = ReportFixture.now.addingTimeInterval(-4 * 86400)
        input.counts = [.init(id: UUID(), key: key, at: counted, recorded: counted, revision: 0, count: 3, sample: true), .init(id: UUID(), key: wafer, at: counted, recorded: counted, revision: 0, count: 6, sample: true)]
        input.changes = [ReportChange(id: UUID(), key: wafer, at: ReportFixture.now.addingTimeInterval(-3 * 86400), recorded: ReportFixture.now, revision: 0, sample: true), ReportChange(id: UUID(), key: key, at: ReportFixture.now.addingTimeInterval(-86400), recorded: ReportFixture.now, revision: 0, sample: true)]
        input.supplies = [.init(key: key, threshold: 3)]
        let snapshot = try ReportFixture.snapshot(input, options: options)
        var images: [UUID: UIImage] = [:]
        for group in snapshot.photos { for (index, photo) in group.selected.enumerated() { images[photo.id] = UIImage(data: try DemoPhotoArtwork.data(kind: group.kind, index: index + 1)) } }
        let data = try ReportRenderer.render(snapshot, images: images), text = try inspect(data)
        XCTAssertTrue(text.contains("FICTIONAL SAMPLE DATA")); XCTAssertTrue(text.contains("LOW")); XCTAssertFalse(text.contains("PRIVATE_PATIENT_NAME")); attach(data, name: "Report-demo.pdf")
    }
    func testNumberFormattingPreservesTinyPositiveValues() {
        XCTAssertEqual(ReportRenderer.number(0), "0"); XCTAssertEqual(ReportRenderer.number(0.001), "<0.1"); XCTAssertEqual(ReportRenderer.axisNumber(3_000_000), "3M"); XCTAssertEqual(ReportRenderer.axisNumber(1200), "1.2k")
    }
}
