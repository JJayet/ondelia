import XCTest

/// A Settings row answers a tap anywhere on it, the empty middle included.
@MainActor
final class SettingsRowUITests: AudiobookUITestCase {
    func testTapInTheMiddleOpensHardcover() { assertMiddleOpens("Hardcover") }

    func testTapInTheMiddleOpensAudiobookShelf() { assertMiddleOpens("AudiobookShelf") }

    private func assertMiddleOpens(_ name: String) {
        settingsTab.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(app.buttons["Teal"].waitForExistence(timeout: 5), app.debugDescription)
        // The rows further down are made as they come into view.
        for _ in 0..<8 where !row.exists || !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.exists, app.debugDescription)
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5)).tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 3), app.debugDescription)
    }
}
