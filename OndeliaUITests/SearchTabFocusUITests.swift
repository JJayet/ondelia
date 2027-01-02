import XCTest

/// Tapping the Search tab while it is already shown puts the cursor in the search field.
final class SearchTabFocusUITests: AudiobookUITestCase {
    func testRetappingSearchTabFocusesField() {
        let searchTab = app.buttons.matching(NSPredicate(format: "label == 'Search'")).firstMatch
        XCTAssertTrue(searchTab.waitForExistence(timeout: 5))
        // Open, the tab is the search field itself on iPhone: its button is gone, and its place stays.
        let place = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: searchTab.frame.midX, dy: searchTab.frame.midY))
        place.tap()
        XCTAssertTrue(app.navigationBars["Search"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The first tap only opens the tab")

        place.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
    }
}
