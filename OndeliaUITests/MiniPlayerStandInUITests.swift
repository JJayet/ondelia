import XCTest

/// The mini player keeps away while a play button for the same audiobook is on screen, and takes
/// over when that button scrolls off.
@MainActor
final class MiniPlayerStandInUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] {
        ["--reset-state", "--seed-showcase", "-sync.iCloud", "NO", "-library.viewMode", "list"]
    }

    func testMiniPlayerTakesOverFromTheLibraryButton() throws {
        libraryTab.tap()
        let button = app.buttons[AccessibilityIdentifiers.Library.heroPlayButton]
        XCTAssertTrue(button.waitForExistence(timeout: 10), app.debugDescription)
        button.tap()

        let mini = app.buttons[AccessibilityIdentifiers.MiniPlayer.playPauseButton]
        XCTAssertTrue(mini.waitForNonExistence(timeout: 3), "The library's own button stands in for it")
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(mini.waitForExistence(timeout: 3), "Nothing else plays or pauses now:\n\(app.debugDescription)")
        app.swipeDown()
        app.swipeDown()
        XCTAssertTrue(mini.waitForNonExistence(timeout: 3), "The library's button is back")
    }
}
