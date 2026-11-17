import SwiftData
import XCTest
@testable import StomaSphere

@MainActor final class MealTests: XCTestCase {
    func testMealRulesUseConfirmedDetailsAndCombinedPortions() {
        let id = UUID()
        let rule = MealPlanRule(profileID: id, food: "White rice", avoid: false, preparation: "Steamed",
                                ingredients: "rice, water", maximumGrams: 60)
        let avoid = MealPlanRule(profileID: id, food: "Peach", avoid: true, preparation: "",
                                 ingredients: "", maximumGrams: nil)
        var rice = MealFoodDraft(name: " white  rice ", preparation: "", ingredients: "", amount: 32)
        XCTAssertEqual(MealPlan.check(rice, in: [rice], against: []), .noRule)
        XCTAssertEqual(MealPlan.check(rice, in: [rice], against: [rule]), .needsDetails)
        rice.preparation = "steamed"
        rice.ingredients = "Water, RICE"
        XCTAssertEqual(MealPlan.check(rice, in: [rice], against: [rule]), .matches)
        XCTAssertEqual(MealPlan.check(rice, in: [rice, rice], against: [rule]), .differs)
        var serving = rice
        serving.unit = "serving"
        XCTAssertTrue(serving.canLog)
        XCTAssertEqual(MealPlan.check(rice, in: [rice, serving], against: [rule]), .needsDetails)
        rice.ingredients += ", butter"
        XCTAssertEqual(MealPlan.check(rice, in: [rice], against: [rule]), .differs)
        let peach = MealFoodDraft(name: "Peach")
        XCTAssertEqual(MealPlan.check(peach, in: [peach], against: [avoid]), .differs)
        let smoothie = MealFoodDraft(name: "Smoothie", ingredients: "yogurt, peach")
        XCTAssertEqual(MealPlan.check(smoothie, in: [smoothie], against: [avoid]), .differs)
    }

    func testConfirmedFoodsShareOneProtectedNotebookPhotoAndLastRemovalCleansItUp() throws {
        let schema = CareSchema.schema
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        let context = container.mainContext
        let photo = try PhotoImageProcessor.prepare(data: PhotoFixture.data(metadata: true))
        let rice = MealFoodDraft(name: "White rice", preparation: "steamed", ingredients: "rice, water", amount: 45)
        let carrot = MealFoodDraft(name: "Carrot", preparation: "cooked", ingredients: "carrot", amount: 20)
        try MealJournal.save(photo, foods: [rice, carrot], timestamp: Date(), context: context)
        let photos = try context.fetch(FetchDescriptor<MealPhoto>())
        let foods = try context.fetch(FetchDescriptor<IntakeEntry>(sortBy: [SortDescriptor(\.name)]))
        XCTAssertEqual(photos.count, 1)
        XCTAssertEqual(foods.map(\.name), ["Carrot", "White rice"])
        XCTAssertEqual(foods.map(\.mealPhotoID), [photos.first?.id, photos.first?.id])
        XCTAssertEqual(foods.map(\.mealPreparation), ["cooked", "steamed"])
        XCTAssertEqual(foods.map(\.amount), [20, 45])
        XCTAssertEqual(try MealJournal.photo(for: XCTUnwrap(photos.first?.id), context: context)?.jpeg, photo.data)
        try MealJournal.remove(foods[0], context: context)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealPhoto>()), 1)
        try MealJournal.remove(foods[1], context: context)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealPhoto>()), 0)
    }
}

final class MealRecognitionBenchmarkTests: XCTestCase {
    func testLabeledPhotos() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["MEAL_BENCHMARK_DIR"] ?? environment["TEST_RUNNER_MEAL_BENCHMARK_DIR"] else {
            throw XCTSkip("Set MEAL_BENCHMARK_DIR to the labeled photos and manifest.")
        }
        let path = URL(fileURLWithPath: directory)
        let manifest = try String(contentsOf: path.appending(path: "manifest.csv"), encoding: .utf8)
        var report: [String] = []
        var topOne = 0
        var topThree = 0
        var anySuggestion = 0
        for row in manifest.split(whereSeparator: \.isNewline) {
            let columns = row.split(separator: ",")
            XCTAssertEqual(columns.count, 2)
            guard columns.count == 2 else { continue }
            let id = String(columns[0])
            let expected = String(columns[1])
            let data = try Data(contentsOf: path.appending(path: "images").appending(path: id + ".jpg"))
            let prepared = try PhotoImageProcessor.prepare(data: data)
            let names = try MealRecognition.suggestions(for: prepared.data)
            if names.first == expected { topOne += 1 }
            if names.contains(expected) { topThree += 1 }
            if !names.isEmpty { anySuggestion += 1 }
            report.append("\(id),\(expected),\(names.joined(separator: "|"))")
        }
        XCTAssertFalse(report.isEmpty)
        let totals = "Top 1: \(topOne)/\(report.count) · Top 3: \(topThree)/\(report.count) · Any suggestion: \(anySuggestion)/\(report.count)"
        print(totals)
        let attachment = XCTAttachment(string: ([totals, "image,expected,suggestions"] + report).joined(separator: "\n"))
        attachment.name = "Meal recognition results"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
