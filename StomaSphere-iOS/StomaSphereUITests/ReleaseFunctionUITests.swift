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
        let frequency = app.steppers["output-frequency"]
        for _ in 0..<12 {
            if frequency.exists, frequency.frame.minY > 100, frequency.frame.maxY < app.frame.maxY - 80 { break }
            app.swipeUp()
        }
        XCTAssertTrue(frequency.exists)
        // SwiftUI exposes this as one adjustable element on iOS 18; its visual
        // plus button is the trailing half of the observed stepper frame.
        frequency.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["attach-output-photo"].exists)
        scrollTo(app.buttons["save-output"], in: app); app.buttons["save-output"].tap(); waitForOutputClose(app)
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.buttons.containing(.staticText, identifier: "87 mL output").firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2 pouch emptyings"].exists)
    }
    func testOutputPhotoImportPersistsAndCanBeRemoved() throws {
        guard (ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "").contains("StomaSphere Phase 3 QA") else {
            throw XCTSkip("Requires the dedicated QA simulator containing only the fictional photo fixture.")
        }
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        XCTAssertTrue(app.buttons["quick-output"].waitForExistence(timeout: 10)); app.buttons["quick-output"].tap()
        let amount = app.textFields["output-amount"]; amount.tap(); amount.typeText("93"); if app.buttons["dismiss-output-keyboard"].waitForExistence(timeout: 3) { app.buttons["dismiss-output-keyboard"].tap() }
        scrollTo(app.buttons["attach-output-photo"], in: app); app.buttons["attach-output-photo"].tap()
        let asset = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo' OR label BEGINSWITH 'Image'")).firstMatch
        XCTAssertTrue(asset.waitForExistence(timeout: 20)); asset.tap()
        if app.buttons["Add"].exists { app.buttons["Add"].tap() }
        let preview = app.images["Output photo preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        scrollTo(app.buttons["save-output"], in: app); app.buttons["save-output"].tap(); waitForOutputClose(app)
        app.tabBars.buttons["Journal"].tap()
        let row = app.buttons.containing(.staticText, identifier: "93 mL output").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.tap()
        let attached = app.images["Attached output photo"]; scrollTo(attached, in: app)
        XCTAssertTrue(attached.exists)
        app.buttons["Remove attachment"].tap()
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
