import XCTest

/// What is behind the player's "···". iPad and Mac keep the text and the bookmarks in sight instead, in a
/// panel beside the controls.
final class PlayerChipsUITests: AudiobookUITestCase {
    private func openMore() {
        let more = app.buttons[AccessibilityIdentifiers.Player.moreButton]
        XCTAssertTrue(more.waitForExistence(timeout: 3), app.debugDescription)
        more.tap()
    }

    func testReadingAlongTakesTheCoversPlace() throws {
        try navigateToPlayer()
        let panelTab = app.buttons[AccessibilityIdentifiers.Player.textTab]
        if panelTab.waitForExistence(timeout: 2) {
            panelTab.tap()
        } else {
            openMore()
            let entry = app.buttons["Read Along"]
            XCTAssertTrue(entry.waitForExistence(timeout: 5), app.debugDescription)
            entry.tap()
        }
        let search = app.buttons["Search the Text"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "On screen instead:\n\(app.debugDescription)")
        search.tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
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
