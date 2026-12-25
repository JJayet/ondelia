import XCTest

@MainActor
final class SettingsAccentColorUITests: XCTestCase {
    func testAColorCanBeChosen() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-onboarding.completed", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        settings.tap()

        let names = ["Teal", "Blue", "Violet", "Rose", "Coral", "Amber", "Sage", "Ivory"]
        XCTAssertTrue(app.buttons["Coral"].waitForExistence(timeout: 10))
        let original = names.first { app.buttons[$0].isSelected }
        for name in ["Coral", original ?? "Teal"] {
            app.buttons[name].tap()
            XCTAssertTrue(app.buttons[name].isSelected)
            XCTAssertEqual(names.filter { app.buttons[$0].isSelected }, [name], "Only one color is chosen.")
        }
    }
}
