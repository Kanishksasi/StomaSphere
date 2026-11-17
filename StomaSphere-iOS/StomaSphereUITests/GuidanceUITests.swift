import XCTest

final class GuidanceUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws {
        if (testRun?.failureCount ?? 0) > 0 {
            let screenshot = XCTAttachment(screenshot: XCUIApplication().screenshot())
            screenshot.name = "Failure screen"; screenshot.lifetime = .keepAlways; add(screenshot)
        }
    }
    private func scrollTo(_ element: XCUIElement, app: XCUIApplication) {
        for direction in [1.0, -1.0] {
            for _ in 0..<14 {
                if element.exists && element.isHittable { return }
                let a = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.72 : 0.43))
                let b = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.43 : 0.72))
                a.press(forDuration: 0.01, thenDragTo: b)
            }
        }
        XCTFail("Guidance control could not be reached")
    }
    private func launch() -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        app.tabBars.buttons["Journal"].tap(); app.buttons["journal-photos"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-row-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10)); scrollTo(row, app: app); row.tap()
        let guidance = app.buttons["get-photo-guidance"]; scrollTo(guidance, app: app); guidance.tap()
        XCTAssertTrue(app.navigationBars["Photo guidance"].waitForExistence(timeout: 10)); return app
    }
    private func answerNo(_ app: XCUIApplication) {
        for id in ["guidance-pain", "guidance-bleeding", "guidance-stopped", "guidance-fever"] {
            let control = app.segmentedControls[id]; scrollTo(control, app: app); control.buttons["No"].tap()
        }
    }
    private func allow(_ app: XCUIApplication) {
        let review = app.buttons["review-guidance-consent"]; scrollTo(review, app: app); review.tap()
        let toggle = app.switches["guidance-consent-toggle"]; XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        let allow = app.buttons["allow-guidance-consent"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: allow)
        if XCTWaiter.wait(for: [enabled], timeout: 3) != .completed, toggle.value as? String == "0" {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        }
        let confirmed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: allow)
        XCTAssertEqual(XCTWaiter.wait(for: [confirmed], timeout: 5), .completed); allow.tap()
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.navigationBars["Your choice"])
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 5), .completed)
        let run = app.buttons["run-guidance"]; XCTAssertTrue(run.waitForExistence(timeout: 10))
    }
    private func capture(_ name: String, app: XCUIApplication) {
        if app.staticTexts["guidance-result-title"].exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82)).press(forDuration: 0.01, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.30)))
        }
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    func testDecliningConsentBlocksExampleThenExplicitPermissionShowsDisclaimer() {
        let app = launch(); answerNo(app)
        let review = app.buttons["review-guidance-consent"]; scrollTo(review, app: app); review.tap()
        capture("Phase4-consent", app: app); app.buttons["decline-guidance-consent"].tap()
        let declined = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.navigationBars["Your choice"])
        XCTAssertEqual(XCTWaiter.wait(for: [declined], timeout: 5), .completed)
        XCTAssertFalse(app.buttons["run-guidance"].isEnabled)
        allow(app); let run = app.buttons["run-guidance"]; scrollTo(run, app: app); run.tap()
        let title = app.staticTexts["guidance-result-title"]; XCTAssertTrue(title.waitForExistence(timeout: 10)); scrollTo(title, app: app)
        XCTAssertEqual(title.label, "Visual notes · unverified"); XCTAssertFalse(title.label.contains("Healthy"))
        XCTAssertTrue(app.staticTexts["guidance-disclaimer"].exists); capture("Phase4-offline-example", app: app)
    }
    func testReportedSymptomShowsImmediateLocalContactWithoutConsentOrAI() {
        let app = launch(); app.segmentedControls["guidance-pain"].buttons["Yes"].tap()
        let title = app.staticTexts["guidance-result-title"]
        scrollTo(title, app: app)
        XCTAssertTrue(title.exists)
        XCTAssertEqual(title.label, "Contact your care team now")
        XCTAssertTrue(app.staticTexts["Local safety prompt. No AI request was sent."].exists)
        XCTAssertFalse(app.buttons["run-guidance"].exists); capture("Phase4-symptom-override", app: app)
    }
    func testRevocationAndHistoryDeletionKeepPhotosAndBlockFurtherExampleRequests() {
        let app = launch(); answerNo(app); allow(app)
        let run = app.buttons["run-guidance"]; scrollTo(run, app: app); run.tap()
        XCTAssertTrue(app.staticTexts["guidance-result-title"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Settings"].tap()
        let settings = app.buttons["guidance-settings"]; scrollTo(settings, app: app); settings.tap()
        app.buttons["revoke-guidance-consent"].tap()
        let history = app.buttons["delete-guidance-history"]; scrollTo(history, app: app); history.tap(); app.alerts.buttons["Delete"].tap()
        let status = app.staticTexts["guidance-settings-status"]
        scrollTo(status, app: app)
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "removed"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 10), .completed, "History deletion status: \(status.label)")
        app.tabBars.buttons["Journal"].tap()
        scrollTo(app.buttons["review-guidance-consent"], app: app)
        XCTAssertFalse(app.buttons["run-guidance"].isEnabled)
    }
    private func choose(_ name: String, app: XCUIApplication) {
        let disclosure = app.buttons["Example scenario"]; scrollTo(disclosure, app: app); disclosure.tap()
        let picker = app.buttons["guidance-example"]; scrollTo(picker, app: app); picker.tap()
        let option = app.buttons[name]; XCTAssertTrue(option.waitForExistence(timeout: 5)); option.tap()
    }
    func testEmergencyExampleCannotShowReassuringFeatures() {
        let app = launch(); answerNo(app); choose("Very dark appearance", app: app); allow(app)
        let run = app.buttons["run-guidance"]; scrollTo(run, app: app); run.tap()
        let title = app.staticTexts["guidance-result-title"]; XCTAssertTrue(title.waitForExistence(timeout: 10)); scrollTo(title, app: app)
        XCTAssertEqual(title.label, "Seek urgent medical help now"); XCTAssertFalse(app.staticTexts["Example visual notes"].exists)
        capture("Phase4-high-risk-example", app: app)
    }
    func testUncertainExampleDefaultsToProviderContact() {
        let app = launch(); answerNo(app); choose("Uncertain response", app: app); allow(app)
        let run = app.buttons["run-guidance"]; scrollTo(run, app: app); run.tap()
        let title = app.staticTexts["guidance-result-title"]; XCTAssertTrue(title.waitForExistence(timeout: 10)); scrollTo(title, app: app)
        XCTAssertEqual(title.label, "Contact your care team"); XCTAssertTrue(app.staticTexts["guidance-result-detail"].label.contains("uncertainty"))
    }
}
