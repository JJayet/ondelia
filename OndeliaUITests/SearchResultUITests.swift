import XCTest

/// A search result opens the audiobook's page; a long press plays it or acts on it.
@MainActor
final class SearchResultUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] { ["--reset-state", "--seed-showcase", "-sync.iCloud", "NO"] }

    private func findPiranesi() -> XCUIElement {
        // The iPhone's tab bar gives the label, iPhone Duo's the symbol as identifier.
        let tab = app.buttons.matching(NSPredicate(format: "label == 'Search'")).firstMatch
        tab.tap()
        let field = app.searchFields.firstMatch
        // iPhone Duo, folded, shows the field once the tab is tapped again.
        if !field.waitForExistence(timeout: 2) { tab.tap() }
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        field.tap()
        field.typeText("Piranesi")
        let result = app.descendants(matching: .any)[AccessibilityIdentifiers.Library.searchResult].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5), app.debugDescription)
        return result
    }

    func testTapOpensThePage() {
        findPiranesi().tap()
        XCTAssertTrue(app.buttons[AccessibilityIdentifiers.Library.resumeButton].waitForExistence(timeout: 5), app.debugDescription)
    }

    func testLongPressOffersActions() {
        findPiranesi().press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Listen"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["Mark as Read"].exists)
        app.buttons["Listen"].tap()
        XCTAssertTrue(app.buttons[AccessibilityIdentifiers.Player.playPauseButton].waitForExistence(timeout: 5))
    }
}
