import AppIntents
import XCTest

final class StomaSphereUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws {
        if (testRun?.failureCount ?? 0) > 0 {
            let screenshot = XCTAttachment(screenshot: XCUIApplication().screenshot())
            screenshot.name = "Failure screen"; screenshot.lifetime = .keepAlways; add(screenshot)
        }
    }
    func testOnboardingAndFoodEntry() throws {
        let app = XCUIApplication(); app.launchArguments = ["-uitesting"]; app.launch()
        let consent = app.switches["onboarding-consent"]
        XCTAssertTrue(consent.waitForExistence(timeout: 10)); consent.tap()
        app.buttons["onboarding-begin"].tap()
        let name = app.textFields["onboarding-name"]; XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Sam")
        app.swipeUp(); app.buttons["onboarding-finish"].tap()
        let quick = app.buttons["quick-food"]; XCTAssertTrue(quick.waitForExistence(timeout: 8)); quick.tap()
        let food = app.textFields["intake-name"]; XCTAssertTrue(food.waitForExistence(timeout: 5)); food.tap(); food.typeText("Banana")
        let amount = app.textFields["intake-amount"]; amount.tap(); amount.typeText("1")
        let done = app.buttons["dismiss-intake-keyboard"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        let save = app.buttons["save-intake"]
        scrollTo(save, in: app)
        XCTAssertTrue(save.isHittable)
        save.tap()
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 5), .completed)
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.buttons.containing(.staticText, identifier: "Banana").firstMatch.waitForExistence(timeout: 5))
    }
    func testDemoModeAndBarcodePrefill() throws {
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        XCTAssertTrue(app.buttons["quick-food"].waitForExistence(timeout: 10)); app.buttons["quick-food"].tap()
        app.buttons["Scan a food barcode"].tap()
        app.buttons["Use sample barcode"].tap(); app.buttons["barcode-lookup"].tap()
        XCTAssertTrue(app.staticTexts["barcode-result"].waitForExistence(timeout: 5))
        app.buttons["barcode-use"].tap()
        XCTAssertEqual(app.textFields["intake-name"].value as? String, "Sample white rice")
    }

    func testOutputCanBeSavedEditedAndDeleted() throws {
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        XCTAssertTrue(app.buttons["quick-output"].waitForExistence(timeout: 10)); app.buttons["quick-output"].tap()
        let amount = app.textFields["output-amount"]; XCTAssertTrue(amount.waitForExistence(timeout: 5)); amount.tap(); amount.typeText("80"); if app.buttons["dismiss-output-keyboard"].waitForExistence(timeout: 3) { app.buttons["dismiss-output-keyboard"].tap() }
        scrollTo(app.buttons["save-output"], in: app); app.buttons["save-output"].tap()
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["save-output"])
        XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 10), .completed)
        app.tabBars.buttons["Journal"].tap()
        let row = app.buttons.containing(.staticText, identifier: "80 mL output").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.tap()
        let edit = app.textFields["output-amount"]; XCTAssertTrue(edit.waitForExistence(timeout: 5)); edit.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap(); edit.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + "125"); XCTAssertEqual(edit.value as? String, "125"); if app.buttons["dismiss-output-keyboard"].exists { app.buttons["dismiss-output-keyboard"].tap() }
        scrollTo(app.buttons["save-output"], in: app); app.buttons["save-output"].tap()
        let editClosed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["save-output"])
        XCTAssertEqual(XCTWaiter.wait(for: [editClosed], timeout: 10), .completed)
        let changed = app.buttons.containing(.staticText, identifier: "125 mL output").firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 5)); changed.swipeLeft()
        app.buttons["Delete"].firstMatch.tap(); app.alerts.buttons["Delete"].tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: changed)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 5), .completed)
    }
    func testSampleControlsAddAndRemoveOnlySamples() throws {
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        app.tabBars.buttons["Settings"].tap()
        let remove = app.buttons["Remove fictional sample entries"]
        scrollTo(remove, in: app); remove.tap(); app.buttons["Remove samples"].tap()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["A fresh space for your day"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Today"].tap(); app.buttons["quick-food"].tap(); app.buttons["Scan a food barcode"].tap()
        XCTAssertTrue(app.buttons["Use sample barcode"].waitForExistence(timeout: 5))
        app.navigationBars["Scan food"].buttons["Cancel"].tap(); app.navigationBars["Log food"].buttons["Cancel"].tap()
        app.tabBars.buttons["Settings"].tap()
        let add = app.buttons["Load fictional sample entries"]
        scrollTo(add, in: app); add.tap(); app.buttons["Add samples"].tap()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Fictional sample"].firstMatch.waitForExistence(timeout: 5))
    }
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 { if element.isHittable { return }; app.swipeUp() }
    }
    func testWholeFoodsBrowseLogAndSearch() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-uitesting"]
        app.launch()
        let tab = app.tabBars.buttons["Foods"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()

        let vegetables = app.buttons["whole-food-group-vegetables"]
        XCTAssertTrue(vegetables.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["whole-food-group-fruit"].exists)
        XCTAssertTrue(app.buttons["whole-food-group-grains"].exists)
        XCTAssertTrue(app.buttons["whole-food-group-proteins"].exists)
        XCTAssertTrue(app.buttons["whole-food-group-dairy"].exists)
        let catalog = XCTAttachment(screenshot: app.screenshot())
        catalog.name = "Whole-food groups"
        catalog.lifetime = .keepAlways
        add(catalog)
        vegetables.tap()

        let carrot = app.buttons["log-whole-food-Carrot"]
        XCTAssertTrue(carrot.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["log-whole-food-Banana"].exists)
        carrot.tap()
        let name = app.textFields["intake-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Carrot (peeled and cooked)")
        let amount = app.textFields["intake-amount"]
        amount.tap()
        amount.typeText("1")
        app.buttons["dismiss-intake-keyboard"].tap()
        let save = app.buttons["save-intake"]
        scrollTo(save, in: app)
        save.tap()
        XCTAssertTrue(carrot.waitForExistence(timeout: 5))
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Carrot (peeled and cooked)"].waitForExistence(timeout: 5))

        tab.tap()
        app.navigationBars["Vegetables"].buttons.firstMatch.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("steamed")
        XCTAssertTrue(app.buttons["log-whole-food-White rice"].waitForExistence(timeout: 5))
        XCTAssertFalse(carrot.exists)
    }
}
