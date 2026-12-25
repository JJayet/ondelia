import XCTest

/// The highlights of an update show at launch, and again from Settings.
@MainActor
final class WhatsNewUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] {
        ["--show-whats-new", "-onboarding.completed", "YES", "-whatsNew.seen", "1.51"]
    }

    private var title: XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'What’s New in Ondelia'")).firstMatch
    }

    func testShownAfterAnUpdateAndFromSettings() {
        XCTAssertTrue(title.waitForExistence(timeout: 5), app.debugDescription)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "whats-new"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["Continue"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 3))

        settingsTab.tap()
        let row = app.buttons["What’s New"]
        XCTAssertTrue(app.buttons["Teal"].waitForExistence(timeout: 5), app.debugDescription)
        // The rows further down are made as they come into view.
        for _ in 0..<8 where !row.exists || !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.exists, app.debugDescription)
        row.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 3), app.debugDescription)
    }
}
