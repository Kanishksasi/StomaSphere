import XCTest

final class PhotoUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch() -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        app.tabBars.buttons["Journal"].tap(); app.buttons["journal-photos"].tap()
        XCTAssertTrue(app.navigationBars["Stoma & skin"].waitForExistence(timeout: 10)); return app
    }
    private func rows(_ app: XCUIApplication) -> XCUIElementQuery { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-row-'")) }
    private func scrollTo(_ element: XCUIElement, app: XCUIApplication) {
        for direction in [1.0, -1.0] {
            for _ in 0..<12 {
                if element.exists && element.isHittable { return }
                let a = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.72 : 0.43))
                let b = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.43 : 0.72))
                a.press(forDuration: 0.01, thenDragTo: b)
            }
        }
        XCTFail("Photo control could not be reached")
    }
    private func field(_ id: String, app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    private func attach(_ name: String, app: XCUIApplication) { let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment) }
    func testPhotoCaptureFallbackCreateEditDeleteAndTypeTimeline() {
        let app = launch(); app.buttons["add-journal-photo"].tap()
        app.buttons["take-journal-photo"].tap()
        XCTAssertTrue(app.staticTexts["photo-form-error"].waitForExistence(timeout: 5))
        app.segmentedControls["new-photo-kind"].buttons["Skin"].tap(); app.buttons["use-demo-photo"].tap()
        XCTAssertTrue(field("photo-preview", app: app).waitForExistence(timeout: 10))
        let notes = field("photo-notes", app: app); notes.tap(); notes.typeText("My local observation")
        scrollTo(app.buttons["save-journal-photo"], app: app); app.buttons["save-journal-photo"].tap()
        XCTAssertTrue(app.navigationBars["Stoma & skin"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.segmentedControls["photo-timeline-kind"].buttons["Skin"].isSelected)
        let latest = rows(app).firstMatch; XCTAssertTrue(latest.waitForExistence(timeout: 5)); scrollTo(latest, app: app); latest.tap()
        XCTAssertEqual(app.staticTexts["photo-detail-notes"].label, "My local observation")
        scrollTo(app.buttons["edit-journal-photo"], app: app); app.buttons["edit-journal-photo"].tap()
        let edit = field("edit-photo-notes", app: app); edit.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.2)).tap()
        edit.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "Updated local note")
        app.buttons["save-photo-details"].tap()
        XCTAssertEqual(app.staticTexts["photo-detail-notes"].label, "Updated local note")
        scrollTo(app.buttons["delete-journal-photo"], app: app); app.buttons["delete-journal-photo"].tap(); app.alerts.buttons["Delete photo"].tap()
        XCTAssertTrue(app.navigationBars["Stoma & skin"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["photo-journal-status"].label.contains("removed"))
        attach("Phase3-photo-timeline", app: app)
    }
    func testTwoPhotosCompareSideBySide() {
        let app = launch(); app.buttons["select-photos-to-compare"].tap()
        let first = rows(app).element(boundBy: 0); scrollTo(first, app: app); first.tap()
        let second = rows(app).element(boundBy: 1); scrollTo(second, app: app); second.tap()
        XCTAssertTrue(app.buttons["compare-selected-photos"].isEnabled); app.buttons["compare-selected-photos"].tap()
        XCTAssertTrue(app.navigationBars["Compare photos"].waitForExistence(timeout: 5))
        attach("Phase3-photo-comparison", app: app)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'comparison-photo-'")).count, 2)
        app.buttons["Done"].tap()
    }
    func testDeletingAComparedPhotoReturnsToSafeComparisonState() {
        let app = launch(); app.buttons["select-photos-to-compare"].tap()
        let first = rows(app).element(boundBy: 0); scrollTo(first, app: app); first.tap()
        let second = rows(app).element(boundBy: 1); scrollTo(second, app: app); second.tap()
        app.buttons["compare-selected-photos"].tap()
        let compared = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'comparison-photo-'")).firstMatch
        XCTAssertTrue(compared.waitForExistence(timeout: 5)); compared.tap()
        scrollTo(app.buttons["delete-journal-photo"], app: app); app.buttons["delete-journal-photo"].tap(); app.alerts.buttons["Delete photo"].tap()
        XCTAssertTrue(app.staticTexts["Choose two photos again"].waitForExistence(timeout: 5))
    }
    func testShareSheetCanBeOpenedAndCancelledWithoutRemovingPhoto() {
        let app = launch(); let row = rows(app).firstMatch; scrollTo(row, app: app); row.tap()
        scrollTo(app.buttons["share-journal-photo"], app: app); app.buttons["share-journal-photo"].tap()
        let close = app.buttons.matching(NSPredicate(format: "identifier == 'header.closeButton' OR label ==[c] 'close'")).firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 30))
        attach("Phase3-photo-share-preview", app: app); close.tap()
        XCTAssertTrue(app.buttons["share-journal-photo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["photo-detail-notes"].exists)
    }
    func testImportFromSystemPhotoPicker() throws {
        guard (ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "").contains("StomaSphere Phase 3 QA") else {
            throw XCTSkip("Photo import requires the dedicated StomaSphere Phase 3 QA simulator, seeded only with the abstract test fixture.")
        }
        let app = launch(); app.buttons["add-journal-photo"].tap(); app.buttons["choose-journal-photo"].tap()
        let asset = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo' OR label BEGINSWITH 'Image'")).firstMatch
        XCTAssertTrue(asset.waitForExistence(timeout: 20), "The system picker must expose the seeded fixture; never fall back to an unrelated form cell.")
        asset.tap()
        if app.buttons["Add"].exists { app.buttons["Add"].tap() }
        XCTAssertTrue(field("photo-preview", app: app).waitForExistence(timeout: 15))
        let notes = field("photo-notes", app: app); notes.tap(); notes.typeText("Imported test illustration")
        scrollTo(app.buttons["save-journal-photo"], app: app); app.buttons["save-journal-photo"].tap()
        let row = rows(app).firstMatch; scrollTo(row, app: app); row.tap()
        XCTAssertEqual(app.staticTexts["photo-detail-notes"].label, "Imported test illustration")
        attach("Phase3-imported-illustration", app: app)
    }
}
