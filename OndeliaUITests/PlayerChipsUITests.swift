import XCTest

/// The entries of the player's "···" each open a sheet. iPad and Mac keep the bookmarks in sight instead,
/// in a panel beside the controls.
final class PlayerChipsUITests: AudiobookUITestCase {
    private func openMore() {
        let more = app.buttons[AccessibilityIdentifiers.Player.moreButton]
        XCTAssertTrue(more.waitForExistence(timeout: 3), app.debugDescription)
        more.tap()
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
        let panelTab = app.buttons[AccessibilityIdentifiers.Player.bookmarksTab]
        if panelTab.waitForExistence(timeout: 2) {
            panelTab.tap()
        } else {
            openMore()
            let chip = app.buttons[AccessibilityIdentifiers.Player.bookmarksButton]
            XCTAssertTrue(chip.waitForExistence(timeout: 5), app.debugDescription)
            chip.tap()
        }
        XCTAssertTrue(
            app.buttons["bookmarks_add_button"].waitForExistence(timeout: 5),
            "Bookmarks did not open. On screen:\n\(app.debugDescription)"
        )
    }
}
