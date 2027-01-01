import XCTest

/// Back from a Collection, or from a book opened on one, returns to the screen it was opened
/// from. Both were state-driven destinations on the shelf, which SwiftUI stacked out of order.
@MainActor
final class CollectionNavigationUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] { ["--reset-state", "--seed-series"] }

    private var collectionTitle: XCUIElement {
        app.staticTexts[AccessibilityIdentifiers.Library.collectionTitle]
    }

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
        XCTAssertTrue(collectionTitle.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")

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
        XCTAssertTrue(collectionTitle.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")

        let volume = app.buttons.matching(NSPredicate(format: "label CONTAINS 'The Well of Ascension'")).firstMatch
        XCTAssertTrue(volume.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")
        volume.tap()
        XCTAssertTrue(app.buttons[AccessibilityIdentifiers.Library.resumeButton].waitForExistence(timeout: 3))

        backButton.tap()
        XCTAssertTrue(
            collectionTitle.waitForExistence(timeout: 3),
            "Back should return to the Collection. On screen instead:\n\(app.debugDescription)"
        )
    }

    /// Its covers fly in and out with a transition of the app's own, which can cost the swipe back.
    func testSwipeBackFromCollection() throws {
        openCollections()
        let tile = mistborn(in: app.scrollViews.buttons)
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "--seed-series should make a Collection")
        tile.tap()
        XCTAssertTrue(collectionTitle.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")

        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.6))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.6)))
        XCTAssertTrue(
            collectionTitle.waitForNonExistence(timeout: 3),
            "A swipe should lead back to the shelf. On screen instead:\n\(app.debugDescription)"
        )
    }

    /// Added whole from its page, it is one row of Up Next, which leaves and comes back as one and opens
    /// that page.
    func testCollectionStaysTogetherInUpNext() throws {
        openCollections()
        let tile = mistborn(in: app.scrollViews.buttons)
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "--seed-series should make a Collection")
        tile.tap()
        XCTAssertTrue(collectionTitle.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")

        app.buttons["More"].firstMatch.tap()
        let add = app.buttons["Add to “Up Next”"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")
        add.tap()

        backButton.tap()
        let upNext = app.buttons[AccessibilityIdentifiers.Library.upNextRow]
        XCTAssertTrue(upNext.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")
        upNext.tap()

        let group = app.buttons[AccessibilityIdentifiers.Player.upNextGroup]
        XCTAssertTrue(group.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")
        group.swipeLeft()
        let remove = app.buttons[AccessibilityIdentifiers.Player.upNextRemove]
        if remove.waitForExistence(timeout: 2) { remove.tap() }
        XCTAssertTrue(group.waitForNonExistence(timeout: 3))

        app.buttons[AccessibilityIdentifiers.Player.upNextUndo].tap()
        XCTAssertTrue(group.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")
        group.tap()
        XCTAssertTrue(collectionTitle.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")
    }
}
