import XCTest

/// Selection mode: tapping a row's mark toggles it, and an emptied shelf leaves the mode.
@MainActor
final class LibrarySelectionUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] { ["--reset-state", "-library.viewMode", "list"] }

    func testMarkTapSelectsAndEmptyShelfEndsSelecting() throws {
        let row = audiobookRows.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "UITestBootstrap should have seeded an audiobook")

        app.buttons["Select"].tap()
        // By its symbol: iPhone Duo's row runs on under the side bar, so its edge is not the mark's.
        row.images["circle"].firstMatch.tap()
        XCTAssertTrue(
            app.buttons["1 selected"].waitForExistence(timeout: 3),
            "Tapping the mark should select the row. On screen instead:\n\(app.debugDescription)"
        )

        // The row's own: the bar under the shelf has one too.
        row.swipeLeft()
        app.collectionViews.buttons["Delete"].firstMatch.tap()
        app.alerts.buttons["Delete"].tap()

        XCTAssertTrue(
            app.buttons["Select"].waitForExistence(timeout: 3),
            "Deleting the last book should leave selection mode. On screen instead:\n\(app.debugDescription)"
        )
    }
}
