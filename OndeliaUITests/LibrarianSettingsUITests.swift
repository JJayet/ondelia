import XCTest

/// The Librarian leaves the Library once switched off in Settings, and comes back with it.
@MainActor
final class LibrarianSettingsUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] { ["--reset-state", "--seed-series"] }

    func testSwitchTakesItOutOfTheLibraryAndBack() throws {
        let orb = app.buttons[AccessibilityIdentifiers.Library.librarianButton]
        libraryTab.tap()
        XCTAssertTrue(orb.waitForExistence(timeout: 5), app.debugDescription)

        flipSwitch(to: "0")
        libraryTab.tap()
        XCTAssertTrue(app.buttons[AccessibilityIdentifiers.WantToRead.segment].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(orb.exists, app.debugDescription)

        flipSwitch(to: "1")
        libraryTab.tap()
        XCTAssertTrue(orb.waitForExistence(timeout: 5), app.debugDescription)
    }

    /// Nothing is left to choose about credits that are not looked for.
    func testCreditsTurnedOffHaveNothingElseToChoose() {
        let title = "Detect credits"
        let way = app.buttons["Opening and Closing Credits"]
        settingsTab.tap()
        XCTAssertTrue(way.waitForExistence(timeout: 5), app.debugDescription)
        // On iOS 26, the screen once froze as the section got shorter.
        flipSwitch(title, to: "0")
        XCTAssertTrue(way.waitForNonExistence(timeout: 3), app.debugDescription)
        flipSwitch(title, to: "1")
        XCTAssertTrue(way.waitForExistence(timeout: 3), app.debugDescription)
    }

    private func flipSwitch(_ name: String = AccessibilityIdentifiers.Librarian.settingsToggle, to value: String) {
        settingsTab.tap()
        let toggle = app.switches[name].firstMatch
        XCTAssertTrue(toggle.exists || app.buttons["Teal"].waitForExistence(timeout: 5), app.debugDescription)
        // The rows further down are made as they come into view.
        for _ in 0..<8 where !toggle.exists || !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(toggle.exists, app.debugDescription)
        // The switch itself: a tap on its title does nothing.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let flipped = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: toggle)
        wait(for: [flipped], timeout: 3)
    }
}
