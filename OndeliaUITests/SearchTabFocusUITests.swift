import XCTest

/// Tapping the Search tab while it is already shown puts the cursor in the search field.
final class SearchTabFocusUITests: AudiobookUITestCase {
    func testRetappingSearchTabFocusesField() {
        let searchTab = app.buttons.matching(NSPredicate(format: "label == 'Search'")).firstMatch
        XCTAssertTrue(searchTab.waitForExistence(timeout: 5))
        searchTab.tap()
        XCTAssertTrue(app.navigationBars["Search"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The first tap only opens the tab")

        searchTab.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
    }
}
