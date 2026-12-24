import XCTest

/// Hardcover refused the sign-in: the Library shows a button that leads to signing in again.
@MainActor
final class HardcoverSignInUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] {
        ["--reset-state", "--seed-showcase", "-sync.iCloud", "NO", "-hardcover.needsSignIn", "YES"]
    }

    func testLibraryButtonLeadsToSignIn() {
        libraryTab.tap()
        let button = app.buttons[AccessibilityIdentifiers.Library.hardcoverSignInButton]
        XCTAssertTrue(button.waitForExistence(timeout: 10), app.debugDescription)
        attach("hardcover-library")
        button.tap()
        XCTAssertTrue(app.buttons["Sign in again"].waitForExistence(timeout: 5), app.debugDescription)
        attach("hardcover-settings")
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
