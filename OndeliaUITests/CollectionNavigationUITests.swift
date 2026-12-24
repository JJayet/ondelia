import XCTest

/// Back from a Collection, or from a book opened on one, returns to the screen it was opened
/// from. Both were state-driven destinations on the shelf, which SwiftUI stacked out of order.
@MainActor
final class CollectionNavigationUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] { ["--reset-state", "--seed-series"] }

    private var seriesHeader: XCUIElement { app.staticTexts["SERIES"] }

    /// Outside the navigation bar on iPhone Duo.
    private var backButton: XCUIElement { app.buttons["BackButton"].firstMatch }

    private func mistborn(in query: XCUIElementQuery) -> XCUIElement {
        query.matching(NSPredicate(format: "label CONTAINS 'Mistborn'")).firstMatch
    }

    /// The phone's shelf has them on a segment of its own.
    private func openCollections() {
        libraryTab.tap()
        let segment = app.buttons[AccessibilityIdentifiers.Library.collectionsSegment]
        if segment.waitForExistence(timeout: 5) { segment.tap() }
    }

    func testBackFromCollectionReturnsToCollectionsScreen() throws {
        openCollections()
        let seeAll = app.buttons[AccessibilityIdentifiers.Library.seeAllCollections]
        XCTAssertTrue(seeAll.waitForExistence(timeout: 5), "--seed-series should make a Collection")
        seeAll.tap()
        XCTAssertTrue(app.navigationBars["Collections"].waitForExistence(timeout: 3))

        mistborn(in: app.buttons).tap()
        XCTAssertTrue(seriesHeader.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")

        backButton.tap()
        XCTAssertTrue(
            app.navigationBars["Collections"].waitForExistence(timeout: 3),
            "Back should return to Collections. On screen instead:\n\(app.debugDescription)"
        )
    }

    func testBackFromBookReturnsToCollection() throws {
        openCollections()
        let tile = mistborn(in: app.scrollViews.buttons)
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "--seed-series should make a Collection")
        tile.tap()
        XCTAssertTrue(seriesHeader.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")

        let volume = app.buttons.matching(NSPredicate(format: "label CONTAINS 'The Well of Ascension'")).firstMatch
        XCTAssertTrue(volume.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")
        volume.tap()
        XCTAssertTrue(app.buttons[AccessibilityIdentifiers.Library.resumeButton].waitForExistence(timeout: 3))

        backButton.tap()
        XCTAssertTrue(
            seriesHeader.waitForExistence(timeout: 3),
            "Back should return to the Collection. On screen instead:\n\(app.debugDescription)"
        )
    }
}
