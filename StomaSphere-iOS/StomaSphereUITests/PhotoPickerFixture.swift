import XCTest

enum PhotoPickerFixture {
    static func requireStagedLibrary() throws {
        let name = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        guard name == "StomaSphere Photo QA" || name == "StomaSphere Meal QA" || name.hasPrefix("StomaSphere Phase 3 QA") else {
            throw XCTSkip("Import tests require a dedicated QA simulator seeded with the fictional photo fixture.")
        }
    }

    static func selectFirstPhoto(in app: XCUIApplication) {
        let thumbnail = app.images.matching(NSPredicate(
            format: "identifier == 'PXGGridLayout-Info' OR label BEGINSWITH 'Photo,' OR label BEGINSWITH 'Image,'"
        )).firstMatch
        guard thumbnail.waitForExistence(timeout: 20) else {
            XCTFail("The Photos picker did not expose the staged fixture.")
            return
        }
        // Remote Photos thumbnails expose their frame but may lack an XCTest hit point.
        let frame = thumbnail.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX - app.frame.minX, dy: frame.midY - app.frame.minY)).tap()
        if app.buttons["Add"].exists { app.buttons["Add"].tap() }
    }
}
