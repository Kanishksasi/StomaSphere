import XCTest

final class RewardsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws {
        if (testRun?.failureCount ?? 0) > 0 {
            let screenshot = XCTAttachment(screenshot: XCUIApplication().screenshot())
            screenshot.name = "Failure screen"; screenshot.lifetime = .keepAlways; add(screenshot)
        }
    }
    private func scrollTo(_ element: XCUIElement, app: XCUIApplication) {
        for direction in [1.0, -1.0] { for _ in 0..<14 {
            if element.exists && element.isHittable { return }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.72 : 0.43)).press(forDuration: 0.01, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: direction > 0 ? 0.43 : 0.72)))
        } }
        XCTFail("Extras control was not reachable")
    }
    private func launch() -> XCUIApplication { let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch(); return app }
    private func openRewards(_ app: XCUIApplication) {
        let today = app.tabBars.buttons["Today"]; XCTAssertTrue(today.waitForExistence(timeout: 15)); today.tap()
        let button = app.buttons["open-rewards"]; scrollTo(button, app: app); button.tap(); XCTAssertTrue(app.navigationBars["Little wins"].waitForExistence(timeout: 10))
    }
    private func unlock(_ app: XCUIApplication, wrongFirst: Bool = false) {
        let open = app.buttons["open-parent-controls"]; scrollTo(open, app: app); open.tap()
        let pin = app.secureTextFields["parent-pin"]; XCTAssertTrue(pin.waitForExistence(timeout: 10))
        if wrongFirst { pin.tap(); pin.typeText("000000"); app.buttons["submit-parent-pin"].tap(); XCTAssertTrue(app.staticTexts["parent-pin-error"].waitForExistence(timeout: 5)); XCTAssertFalse(app.navigationBars["Parent controls"].exists) }
        pin.tap(); pin.typeText("246810"); app.buttons["submit-parent-pin"].tap(); XCTAssertTrue(app.navigationBars["Parent controls"].waitForExistence(timeout: 10))
    }
    private func attach(_ name: String, app: XCUIApplication) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    func testPINBlocksWrongEntryAndParentCanAddPrizeAndRedeem() {
        let app = launch(); openRewards(app); attach("Phase6-rewards", app: app); unlock(app, wrongFirst: true)
        let addPrize = app.buttons["add-family-prize"]; scrollTo(addPrize, app: app); addPrize.tap()
        let name = app.textFields["prize-name"]; XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Family picnic")
        app.buttons["save-prize"].tap(); XCTAssertTrue(app.navigationBars["Parent controls"].waitForExistence(timeout: 5))
        let redeems = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'redeem-prize-'")); let redeem = redeems.element(boundBy: 1); scrollTo(redeem, app: app); redeem.tap()
        app.alerts.buttons.matching(identifier: "confirm-redemption").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["parent-status"].label.contains("redeemed")); attach("Phase6-parent-controls", app: app)
        app.buttons["close-parent-controls"].tap(); XCTAssertTrue(app.navigationBars["Little wins"].waitForExistence(timeout: 5))
        let balance = app.descendants(matching: .any).matching(identifier: "reward-balance").firstMatch; scrollTo(balance, app: app); XCTAssertEqual(balance.label, "16 tokens")
    }
    func testParentStartsTimerAndChildCanStopWithoutUnlocking() {
        let app = launch(); openRewards(app); unlock(app)
        let start = app.buttons["start-game-timer"]; scrollTo(start, app: app); start.tap()
        XCTAssertTrue(app.staticTexts["parent-status"].label.contains("started")); app.buttons["close-parent-controls"].tap()
        let countdown = app.staticTexts["game-countdown"]; scrollTo(countdown, app: app); XCTAssertTrue(countdown.label.contains("remaining")); attach("Phase6-play-timer", app: app)
        app.buttons["stop-game-timer"].tap(); XCTAssertFalse(countdown.exists)
        let parent = app.buttons["open-parent-controls"]; scrollTo(parent, app: app); parent.tap(); XCTAssertTrue(app.secureTextFields["parent-pin"].waitForExistence(timeout: 5))
    }
    func testBackgroundingLocksParentControlsAndKeepsRewards() {
        let app = launch(); openRewards(app); unlock(app)
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertTrue(app.staticTexts["Parent controls locked"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["toggle-rewards"].exists); app.buttons["close-parent-controls"].tap()
        let parent = app.buttons["open-parent-controls"]; scrollTo(parent, app: app); parent.tap()
        XCTAssertTrue(app.secureTextFields["parent-pin"].waitForExistence(timeout: 5))
    }
    func testBothPouchGuidesFinishWithoutConsumingStock() {
        let app = launch(); app.tabBars.buttons["Care"].tap()
        let guide = app.buttons["care-guide"]; XCTAssertTrue(guide.waitForExistence(timeout: 10)); guide.tap()
        for system in ["Two-piece", "One-piece"] {
            app.buttons["guide-" + system].tap(); XCTAssertEqual(app.staticTexts["guide-progress"].label, "Step 1 of 6")
            if system == "Two-piece" { attach("Phase6-pouch-guide", app: app) }
            for _ in 0..<5 { let next = app.buttons["guide-next"]; scrollTo(next, app: app); next.tap() }
            let done = app.staticTexts["guide-complete"]; scrollTo(done, app: app); XCTAssertTrue(done.exists)
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let wafer = app.staticTexts["stock-wafer"]; scrollTo(wafer, app: app); XCTAssertEqual(wafer.label, "11 remaining")
        let pouch = app.staticTexts["stock-pouch"]; scrollTo(pouch, app: app); XCTAssertEqual(pouch.label, "3 remaining")
    }
    func testFirstTimeParentPINSetupAndRewardsRemainOffUntilEnabled() {
        let app = XCUIApplication(); app.launchArguments = ["-uitesting"]; app.launch()
        let consent = app.switches["onboarding-consent"]; XCTAssertTrue(consent.waitForExistence(timeout: 10))
        scrollTo(consent, app: app); consent.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        let begin = app.buttons["onboarding-begin"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: begin)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        scrollTo(begin, app: app); begin.tap()
        XCTAssertTrue(app.textFields["onboarding-name"].waitForExistence(timeout: 10))
        let finish = app.buttons["onboarding-finish"]; scrollTo(finish, app: app); finish.tap(); openRewards(app)
        let parent = app.buttons["open-parent-controls"]; scrollTo(parent, app: app); parent.tap()
        let pin = app.secureTextFields["parent-pin"]; XCTAssertTrue(pin.waitForExistence(timeout: 10)); pin.tap(); pin.typeText("135790")
        app.secureTextFields["parent-pin-confirm"].tap(); app.secureTextFields["parent-pin-confirm"].typeText("135790"); app.buttons["submit-parent-pin"].tap()
        XCTAssertTrue(app.navigationBars["Parent controls"].waitForExistence(timeout: 10)); XCTAssertEqual(app.buttons["toggle-rewards"].label, "Enable rewards")
        app.buttons["toggle-rewards"].tap(); XCTAssertEqual(app.buttons["toggle-rewards"].label, "Pause rewards"); app.buttons["close-parent-controls"].tap()
        XCTAssertTrue(app.navigationBars["Little wins"].waitForExistence(timeout: 5))
    }
}
