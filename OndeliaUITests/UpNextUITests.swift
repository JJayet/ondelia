import XCTest

/// On a phone, Up Next is a sheet over the screen that asked for it, which is still there once it closes.
@MainActor
final class UpNextUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] { ["--reset-state", "--seed-showcase", "-sync.iCloud", "NO"] }

    private var closeButton: XCUIElement { app.buttons[AccessibilityIdentifiers.Player.upNextCloseButton] }

    /// iPad, Mac and iPhone Duo have a page for it: none is as tall as a phone.
    private func requirePhone() throws {
        let size = app.windows.firstMatch.frame.size
        try XCTSkipIf(size.height < size.width * 1.6, "Up Next is a page here")
    }

    func testSheetOverTheLibrary() throws {
        try requirePhone()
        libraryTab.tap()
        let row = app.buttons[AccessibilityIdentifiers.Library.upNextRow]
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        row.tap()
        XCTAssertTrue(closeButton.waitForExistence(timeout: 3), app.debugDescription)

        closeButton.tap()
        XCTAssertTrue(closeButton.waitForNonExistence(timeout: 3), app.debugDescription)
        XCTAssertTrue(row.isHittable, app.debugDescription)
    }

    /// From under the chapters, two sheets deep: a tap on an audiobook starts it, and the player stays.
    func testSheetOverThePlayer() throws {
        try requirePhone()
        try navigateToPlayer()
        app.buttons[AccessibilityIdentifiers.Player.chaptersButton].tap()
        let next = app.buttons[AccessibilityIdentifiers.Player.nextBookRow]
        XCTAssertTrue(next.waitForExistence(timeout: 3), app.debugDescription)
        next.tap()
        XCTAssertTrue(closeButton.waitForExistence(timeout: 3), app.debugDescription)

        named("The Hero of Ages", in: app.buttons).tap()
        XCTAssertTrue(closeButton.waitForNonExistence(timeout: 3), app.debugDescription)
        app.buttons[AccessibilityIdentifiers.Player.contentsCloseButton].tap()
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 3), app.debugDescription)
        XCTAssertTrue(
            named("The Hero of Ages", in: app.descendants(matching: .any)).waitForExistence(timeout: 3),
            app.debugDescription
        )
    }

    private func named(_ title: String, in query: XCUIElementQuery) -> XCUIElement {
        query.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }
}
