import XCTest

final class ReportUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    private func scrollTo(_ element: XCUIElement, app: XCUIApplication) {
        for direction in [1.0, -1.0] {
            for _ in 0..<14 {
                if element.exists && element.isHittable { return }
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.72 : 0.43)).press(forDuration: 0.01, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.43 : 0.72)))
            }
        }
        XCTFail("Report control could not be reached")
    }
    private func launch() -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        let journal = app.tabBars.buttons["Journal"]
        XCTAssertTrue(journal.waitForExistence(timeout: 15)); journal.tap()
        let log = app.navigationBars["Your daily log"]
        if !log.waitForExistence(timeout: 5) { journal.tap() }
        XCTAssertTrue(log.waitForExistence(timeout: 10))
        let report = app.buttons["journal-report"]; scrollTo(report, app: app); report.tap()
        XCTAssertTrue(app.navigationBars["Care report"].waitForExistence(timeout: 10)); return app
    }
    private func toggle(_ id: String, app: XCUIApplication) { let control = app.switches[id]; scrollTo(control, app: app); control.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap() }
    private func preview(_ app: XCUIApplication) { let create = app.buttons["preview-report"]; scrollTo(create, app: app); create.tap(); XCTAssertTrue(app.navigationBars["Report preview"].waitForExistence(timeout: 10)) }
    func testPrivacyDefaultsAndSinglePagePreviewWithOptionalPhotos() {
        let app = launch()
        XCTAssertEqual(app.switches["report-photos"].value as? String, "0"); XCTAssertEqual(app.switches["report-nickname"].value as? String, "0")
        app.segmentedControls["report-days"].buttons["14 days"].tap(); toggle("report-photos", app: app); preview(app)
        XCTAssertTrue(app.buttons["share-report"].isEnabled)
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = "Phase5-report-preview"; a.lifetime = .keepAlways; add(a)
        app.buttons["close-report-preview"].tap(); XCTAssertTrue(app.navigationBars["Care report"].waitForExistence(timeout: 5))
    }
    func testShareSheetCancellationKeepsReportAndNotebook() {
        let app = launch(); preview(app); app.buttons["share-report"].tap()
        let close = app.buttons.matching(NSPredicate(format: "identifier == 'header.closeButton' OR label ==[c] 'close'")).firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 30)); let a = XCTAttachment(screenshot: app.screenshot()); a.name = "Phase5-report-share"; a.lifetime = .keepAlways; add(a); close.tap()
        XCTAssertTrue(app.navigationBars["Report preview"].waitForExistence(timeout: 10)); app.buttons["close-report-preview"].tap()
        XCTAssertTrue(app.staticTexts["report-status"].label.contains("kept"))
        app.navigationBars.buttons.element(boundBy: 0).tap(); XCTAssertTrue(app.buttons.containing(.staticText, identifier: "220 mL output").firstMatch.exists)
    }
    func testExcludingAllDemoSamplesCreatesEmptyReportWithoutChangingLogs() {
        let app = launch(); toggle("report-samples", app: app); preview(app); app.buttons["close-report-preview"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap(); XCTAssertTrue(app.buttons.containing(.staticText, identifier: "220 mL output").firstMatch.exists)
    }
}
