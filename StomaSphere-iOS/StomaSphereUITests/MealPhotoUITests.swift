import XCTest

final class MealPhotoUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws {
        if let run = testRun, run.failureCount > 0 {
            let screenshot = XCTAttachment(screenshot: XCUIApplication().screenshot())
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
    }

    func testImportedMealChecksCarePlanAndSavesPhotoInJournal() throws {
        guard ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == "StomaSphere Meal QA" else {
            throw XCTSkip("Requires the dedicated simulator seeded with one public banana photo.")
        }
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-uitesting"]
        app.launch()
        app.tabBars.buttons["Foods"].tap()
        app.buttons["open-meal-plan"].tap()
        app.buttons["add-meal-rule"].tap()
        let foodRule = app.textFields["meal-rule-food"]
        XCTAssertTrue(foodRule.waitForExistence(timeout: 5))
        foodRule.tap()
        foodRule.typeText("Banana")
        let avoid = app.switches["meal-rule-avoid"]
        avoid.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(avoid.value as? String, "1")
        XCTAssertTrue(app.buttons["save-meal-rule"].isEnabled)
        app.buttons["save-meal-rule"].tap()
        let row = app.buttons["meal-rule-row"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.value as? String, "Avoid")
        app.navigationBars["Food care plan"].buttons.firstMatch.tap()

        app.buttons["open-meal-photo"].tap()
        let picker = app.buttons["import-meal-photo"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        let asset = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(asset.waitForExistence(timeout: 20))
        // iOS 26 exposes the remote Photos thumbnail and frame but no XCTest hit point.
        let frame = asset.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX - app.frame.minX, dy: frame.midY - app.frame.minY)).tap()
        if app.buttons["Add"].exists { app.buttons["Add"].tap() }
        XCTAssertTrue(app.images["Meal photo preview"].waitForExistence(timeout: 20))

        let suggestion = app.buttons["Use Banana"]
        if suggestion.exists {
            scrollTo(suggestion, in: app)
            suggestion.tap()
        } else {
            let name = app.textFields["meal-food-name"].firstMatch
            scrollTo(name, in: app)
            name.tap()
            name.typeText("Banana")
            app.buttons["finish-meal-field"].tap()
        }
        let amount = app.textFields["meal-amount"].firstMatch
        scrollTo(amount, in: app)
        amount.tap()
        amount.typeText("35")
        app.buttons["finish-meal-field"].tap()
        let check = app.staticTexts["meal-plan-result"].firstMatch
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        XCTAssertEqual(check.label, "Differs from the recorded rule")
        let saved = app.buttons["save-meal-photo"]
        XCTAssertTrue(saved.isEnabled)
        saved.tap()
        XCTAssertTrue(app.buttons["open-meal-photo"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Journal"].tap()
        let entry = app.buttons.containing(.staticText, identifier: "Banana").firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        let photo = app.images["Saved meal photo"]
        scrollTo(photo, in: app)
        XCTAssertTrue(photo.exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Saved meal in the Journal"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.40))
            start.press(forDuration: 0.02, thenDragTo: end)
        }
        XCTAssertTrue(element.exists && element.isHittable)
    }
}
