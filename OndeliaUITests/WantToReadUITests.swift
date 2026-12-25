import XCTest

/// Want to Read is a segment of the phone's shelf, beside the audiobooks and the Collections.
@MainActor
final class WantToReadUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] { ["--reset-state", "--seed-series"] }

    func testSegmentSaysWhatEndsUpThereAndGoesBackToBooks() throws {
        libraryTab.tap()
        let segment = app.buttons[AccessibilityIdentifiers.WantToRead.segment]
        XCTAssertTrue(segment.waitForExistence(timeout: 5))
        segment.tap()

        let empty = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Nothing to read for now'")).firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")
        XCTAssertTrue(segment.isSelected)
        XCTAssertFalse(app.buttons[AccessibilityIdentifiers.Library.sortButton].exists, "There is nothing to sort here")

        app.buttons["Books"].firstMatch.tap()
        XCTAssertTrue(app.buttons[AccessibilityIdentifiers.Library.sortButton].waitForExistence(timeout: 3))
    }
}
