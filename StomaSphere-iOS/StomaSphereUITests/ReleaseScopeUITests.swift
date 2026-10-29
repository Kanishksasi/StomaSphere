import XCTest

final class ReleaseScopeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        #if DEBUG
        throw XCTSkip("Production-scope checks run with the Release configuration.")
        #endif
    }
    func testReleaseHidesUnvalidatedTeachingAndAIAndShowsPrivacy() {
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-uitesting"]; app.launch()
        XCTAssertTrue(app.buttons["quick-food"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["quick-food"].isHittable, "Primary log actions must be visible on the home screen.")
        XCTAssertTrue(app.buttons["quick-output"].isHittable)
        let home = XCTAttachment(screenshot: app.screenshot()); home.name = "Release branded home"; home.lifetime = .keepAlways; add(home)
        XCTAssertFalse(app.tabBars.buttons["Food guide"].exists)
        app.tabBars.buttons["Settings"].tap()
        XCTAssertFalse(app.buttons["guidance-settings"].exists)
        XCTAssertFalse(app.buttons["settings-guide"].exists)
        let privacy = app.buttons["privacy-settings"]
        for _ in 0..<12 { if privacy.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(privacy.exists); privacy.tap()
        XCTAssertTrue(app.navigationBars["Privacy & deletion"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "cannot currently be restored")).firstMatch.exists)
    }
}
