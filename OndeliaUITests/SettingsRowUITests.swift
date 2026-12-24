import XCTest

/// A Settings row answers a tap anywhere on it, the empty middle included.
@MainActor
final class SettingsRowUITests: AudiobookUITestCase {
    func testTapInTheMiddleOpensHardcover() { assertMiddleOpens("Hardcover") }

    func testTapInTheMiddleOpensAudiobookShelf() { assertMiddleOpens("AudiobookShelf") }

    private func assertMiddleOpens(_ name: String) {
        settingsTab.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        for _ in 0..<8 where !row.isHittable { app.swipeUp() }
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5)).tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 3), app.debugDescription)
    }
}
