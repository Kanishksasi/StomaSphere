import XCTest

final class CareCalendarUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws {
        if (testRun?.failureCount ?? 0) > 0 {
            let screenshot = XCTAttachment(screenshot: XCUIApplication().screenshot())
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
    }

    func testCalendarShowsRealRecordsAndExcludesSamples() {
        let app = launch()
        openCalendar(app)
        XCTAssertTrue(app.staticTexts["calendar-day-empty"].exists)
        let calendar = XCTAttachment(screenshot: app.screenshot())
        calendar.name = "Calendar with sample records excluded"
        calendar.lifetime = .keepAlways
        add(calendar)
        app.buttons["Previous month"].tap()
        XCTAssertTrue(app.staticTexts["calendar-day-empty"].exists)
        app.buttons["calendar-today"].tap()
        XCTAssertTrue(app.staticTexts["calendar-day-empty"].exists)
        app.navigationBars["Calendar & goals"].buttons.firstMatch.tap()

        app.buttons["quick-fluids"].tap()
        let name = app.textFields["intake-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Recorded drink")
        app.buttons["dismiss-intake-keyboard"].tap()
        let save = app.buttons["save-intake"]
        scrollTo(save, in: app)
        save.tap()
        XCTAssertTrue(app.buttons["quick-fluids"].waitForExistence(timeout: 5))

        openCalendar(app)
        let drink = app.staticTexts["Recorded drink, 150 mL"]
        scrollTo(drink, in: app)
        XCTAssertFalse(app.staticTexts["calendar-day-empty"].exists)
        XCTAssertFalse(app.staticTexts["Toast & banana, 1 serving"].exists)
        XCTAssertFalse(app.staticTexts["Water, 350 mL"].exists)
        XCTAssertTrue(app.staticTexts["Fluid intake · 150 mL"].exists)
    }

    func testNextWeekAndMonthGoalsStaySeparateAndTrackCompletion() {
        let app = launch()
        openCalendar(app)
        let goals = app.buttons["open-care-goals"]
        scrollTo(goals, in: app)
        goals.tap()
        XCTAssertTrue(app.navigationBars["Goals"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["goals-empty"].exists)

        app.buttons["Next week"].tap()
        addGoal("Review next week", in: app)
        app.buttons["toggle-care-goal"].tap()
        let weekly = app.buttons["Edit Review next week"]
        XCTAssertEqual(weekly.value as? String, "Complete")

        app.buttons["This week"].tap()
        XCTAssertTrue(app.staticTexts["goals-empty"].exists)
        app.buttons["Monthly"].tap()
        addGoal("Review this month", in: app)
        XCTAssertTrue(app.buttons["Edit Review this month"].exists)
        XCTAssertFalse(weekly.exists)

        app.buttons["Weekly"].tap()
        app.buttons["Next week"].tap()
        XCTAssertEqual(weekly.value as? String, "Complete")
        XCTAssertFalse(app.buttons["Edit Review this month"].exists)
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-uitesting"]
        app.launch()
        return app
    }

    private func openCalendar(_ app: XCUIApplication) {
        let calendar = app.buttons["open-care-calendar"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 10))
        scrollTo(calendar, in: app)
        calendar.tap()
        XCTAssertTrue(app.navigationBars["Calendar & goals"].waitForExistence(timeout: 5))
    }

    private func addGoal(_ title: String, in app: XCUIApplication) {
        app.buttons["add-care-goal"].tap()
        let field = app.descendants(matching: .any).matching(identifier: "care-goal-title").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(title)
        app.buttons["save-care-goal"].tap()
        XCTAssertTrue(app.buttons["Edit \(title)"].waitForExistence(timeout: 5))
    }

    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }
}
