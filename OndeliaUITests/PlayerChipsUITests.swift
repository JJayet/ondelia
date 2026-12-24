import XCTest

/// The entries of the player's "···" each open a sheet.
final class PlayerChipsUITests: AudiobookUITestCase {
    /// Regular width has them as chips of their own.
    private func openMore() {
        let more = app.buttons[AccessibilityIdentifiers.Player.moreButton]
        if more.waitForExistence(timeout: 3) { more.tap() }
    }

    func testTranscriptChipOpensSheet() throws {
        try navigateToPlayer()
        openMore()
        let chip = app.buttons["Transcript"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5), app.debugDescription)
        chip.tap()
        XCTAssertTrue(
            app.navigationBars.firstMatch.waitForExistence(timeout: 5),
            "Transcript sheet did not open. On screen:\n\(app.debugDescription)"
        )
    }

    func testBookmarksChipOpensSheet() throws {
        try navigateToPlayer()
        openMore()
        let chip = app.buttons[AccessibilityIdentifiers.Player.bookmarksButton]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        chip.tap()
        XCTAssertTrue(
            app.buttons["bookmarks_add_button"].waitForExistence(timeout: 5),
            "Bookmarks sheet did not open. On screen:\n\(app.debugDescription)"
        )
    }
}
