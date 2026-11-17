import XCTest

final class ReleaseFunctionUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws {
        if (testRun?.failureCount ?? 0) > 0 {
            let screenshot = XCTAttachment(screenshot: XCUIApplication().screenshot())
            screenshot.name = "Failure screen"; screenshot.lifetime = .keepAlways; add(screenshot)
        }
    }
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        for direction in [1.0, -1.0] {
            for _ in 0..<16 {
                if element.exists && element.isHittable { return }
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.72 : 0.43))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.43 : 0.72))
                start.press(forDuration: 0.01, thenDragTo: end)
            }
        }
        let snapshot = XCTAttachment(screenshot: app.screenshot()); snapshot.lifetime = .keepAlways; add(snapshot)
        XCTFail("Control could not be reached")
    }
    private func waitForOutputClose(_ app: XCUIApplication) {
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["save-output"])
        XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 10), .completed)
    }
    func testOutputFrequencySavesAndShowsInJournal() {
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        XCTAssertTrue(app.buttons["quick-output"].waitForExistence(timeout: 10)); app.buttons["quick-output"].tap()
        let amount = app.textFields["output-amount"]; amount.tap(); amount.typeText("87"); if app.buttons["dismiss-output-keyboard"].waitForExistence(timeout: 3) { app.buttons["dismiss-output-keyboard"].tap() }
        let increment = app.buttons["output-frequency-Increment"]
        scrollTo(increment, in: app)
        increment.tap()
        scrollTo(app.buttons["save-output"], in: app); app.buttons["save-output"].tap(); waitForOutputClose(app)
        app.tabBars.buttons["Journal"].tap()
        let row = app.buttons.containing(.staticText, identifier: "87 mL output").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("2 pouch emptyings"), row.label)
    }
    func testOutputPhotoImportPersistsAndCanBeRemoved() throws {
        try PhotoPickerFixture.requireStagedLibrary()
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        XCTAssertTrue(app.buttons["quick-output"].waitForExistence(timeout: 10)); app.buttons["quick-output"].tap()
        let amount = app.textFields["output-amount"]; amount.tap(); amount.typeText("93"); if app.buttons["dismiss-output-keyboard"].waitForExistence(timeout: 3) { app.buttons["dismiss-output-keyboard"].tap() }
        scrollTo(app.buttons["attach-output-photo"], in: app); app.buttons["attach-output-photo"].tap()
        PhotoPickerFixture.selectFirstPhoto(in: app)
        let preview = app.images["Output photo preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        scrollTo(app.buttons["save-output"], in: app); app.buttons["save-output"].tap(); waitForOutputClose(app)
        app.tabBars.buttons["Journal"].tap()
        let row = app.buttons.containing(.staticText, identifier: "93 mL output").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.tap()
        let attached = app.images["Attached output photo"]; scrollTo(attached, in: app)
        XCTAssertTrue(attached.exists)
        let remove = app.buttons["Remove attachment"]
        scrollTo(remove, in: app)
        remove.tap()
        scrollTo(app.buttons["save-output"], in: app); app.buttons["save-output"].tap(); waitForOutputClose(app)
        row.tap(); scrollTo(app.buttons["attach-output-photo"], in: app)
        XCTAssertFalse(app.images["Attached output photo"].exists)
    }
    func testExplicitNotebookDeletionReturnsToOnboarding() {
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        XCTAssertTrue(app.buttons["quick-output"].waitForExistence(timeout: 10)); app.tabBars.buttons["Settings"].tap()
        scrollTo(app.buttons["privacy-settings"], in: app); app.buttons["privacy-settings"].tap()
        scrollTo(app.buttons["delete-notebook"], in: app); app.buttons["delete-notebook"].tap()
        app.sheets.buttons["Delete all local data"].tap()
        XCTAssertTrue(app.switches["onboarding-consent"].waitForExistence(timeout: 10))
    }
}
