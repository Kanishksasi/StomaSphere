import XCTest

final class ApplianceUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch() -> XCUIApplication { let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch(); return app }
    private func scrollTo(_ element: XCUIElement, app: XCUIApplication) {
        for direction in [1.0, -1.0] {
            for _ in 0..<16 {
                if element.exists && element.isHittable { return }
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.72 : 0.43))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.43 : 0.72))
                start.press(forDuration: 0.01, thenDragTo: end)
            }
        }
        XCTFail("Could not scroll to the requested control")
    }
    private func replace(_ field: XCUIElement, with text: String) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        let count = (field.value as? String ?? "").count
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: count) + text)
    }
    func testChangeCorrectionAndDeleteRecalculateStock() {
        let app = launch(); app.tabBars.buttons["Care"].tap()
        let change = app.buttons["care-change-pouch"]; XCTAssertTrue(change.waitForExistence(timeout: 10)); change.tap()
        let pouch = app.staticTexts["stock-pouch"]; scrollTo(pouch, app: app); XCTAssertEqual(pouch.label, "2 remaining")
        app.swipeDown(); app.buttons["care-history"].tap()
        let latest = app.buttons.containing(.staticText, identifier: "Pouch changed").firstMatch
        XCTAssertTrue(latest.waitForExistence(timeout: 5)); latest.tap()
        let itemPicker = app.buttons["edit-care-item"]
        XCTAssertTrue(itemPicker.waitForExistence(timeout: 5)); itemPicker.tap()
        let waferChoice = app.buttons["Wafer"]
        // A tap during the sheet transition can be ignored by the system menu.
        if !waferChoice.waitForExistence(timeout: 3) { itemPicker.tap() }
        XCTAssertTrue(waferChoice.waitForExistence(timeout: 5)); waferChoice.tap()
        app.buttons["save-change-correction"].tap()
        let corrected = app.buttons.containing(.staticText, identifier: "Wafer changed").firstMatch
        XCTAssertTrue(corrected.waitForExistence(timeout: 5)); corrected.swipeLeft(); app.buttons["Delete"].firstMatch.tap(); app.alerts.buttons["Remove change"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let stock = app.staticTexts["stock-pouch"]; scrollTo(stock, app: app); XCTAssertEqual(stock.label, "3 remaining")
        let wafer = app.staticTexts["stock-wafer"]; scrollTo(wafer, app: app); XCTAssertEqual(wafer.label, "11 remaining")
    }
    func testMonthlyCountLowBannerAndFactualLoggingAtZeroStock() {
        let app = launch(); app.tabBars.buttons["Care"].tap()
        let count = app.buttons["count-pouch"]; scrollTo(count, app: app); count.tap()
        let field = app.textFields["supply-count"]; XCTAssertTrue(field.waitForExistence(timeout: 5)); replace(field, with: "1")
        app.buttons["dismiss-supply-keyboard"].tap()
        scrollTo(app.buttons["save-supply-count"], app: app); app.buttons["save-supply-count"].tap()
        let stock = app.staticTexts["stock-pouch"]; XCTAssertTrue(stock.waitForExistence(timeout: 5)); scrollTo(stock, app: app); XCTAssertEqual(stock.label, "1 remaining")
        XCTAssertTrue(app.staticTexts["low-stock-pouch"].exists)
        app.swipeDown(); app.buttons["care-change-pouch"].tap()
        app.buttons["care-change-pouch"].tap()
        XCTAssertTrue(app.staticTexts["care-status"].label.contains("changed"))
        scrollTo(stock, app: app); XCTAssertEqual(stock.label, "Recount needed (-1 discrepancy)")
    }
    func testSettingsSystemSwitchRebuildsRelevantItemsAndSchedules() {
        let app = launch(); app.tabBars.buttons["Settings"].tap()
        app.buttons["settings-system"].tap(); app.buttons["One-piece"].tap()
        scrollTo(app.buttons["save-settings"], app: app); app.buttons["save-settings"].tap()
        app.tabBars.buttons["Care"].tap()
        XCTAssertTrue(app.buttons["care-change-unit"].waitForExistence(timeout: 5)); XCTAssertFalse(app.buttons["care-change-wafer"].exists); XCTAssertFalse(app.buttons["care-change-pouch"].exists)
        let count = app.buttons["count-unit"]; scrollTo(count, app: app); count.tap()
        let field = app.textFields["supply-count"]; XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap(); field.typeText("5")
        app.buttons["dismiss-supply-keyboard"].tap()
        scrollTo(app.buttons["save-supply-count"], app: app); app.buttons["save-supply-count"].tap()
        app.swipeDown(); app.buttons["care-change-unit"].tap()
        let stock = app.staticTexts["stock-unit"]; scrollTo(stock, app: app); XCTAssertEqual(stock.label, "4 remaining")
    }
}
