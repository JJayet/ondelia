import XCTest

/// The mini player stays while an audiobook is loaded, whatever else on screen can play it:
/// showing and hiding it as the library scrolled made the scrolling stutter.
@MainActor
final class MiniPlayerStaysUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] {
        ["--reset-state", "--seed-showcase", "-sync.iCloud", "NO", "-library.viewMode", "list"]
    }

    func testMiniPlayerStaysBesideTheLibraryButton() throws {
        libraryTab.tap()
        let button = app.buttons[AccessibilityIdentifiers.Library.heroPlayButton]
        XCTAssertTrue(button.waitForExistence(timeout: 10), app.debugDescription)
        button.tap()

        let mini = app.buttons[AccessibilityIdentifiers.MiniPlayer.playPauseButton]
        XCTAssertTrue(mini.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(button.exists)
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(mini.waitForExistence(timeout: 3), app.debugDescription)
        app.swipeDown()
        app.swipeDown()
        XCTAssertTrue(mini.waitForExistence(timeout: 3), app.debugDescription)
    }
}
