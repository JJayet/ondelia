import XCTest

/// Walks through the first launch in French, the longer of the two languages, without clearing
/// the listener's library.
@MainActor
final class OnboardingLayoutUITests: XCTestCase {
    func testEveryStepFitsAndLeadsToTheNext() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-onboarding.completed", "NO", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()

        let start = app.buttons["Commencer"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        capture(app, name: "Welcome")
        shown("Commencer", in: app)?.tap()

        XCTAssertTrue(app.staticTexts["À vos couleurs"].waitForExistence(timeout: 5))
        let teal = app.buttons["Bleu sarcelle"]
        XCTAssertTrue(teal.waitForExistence(timeout: 5))
        XCTAssertTrue(teal.isHittable)
        XCTAssertTrue(app.buttons["Ivoire"].isHittable)
        capture(app, name: "Colors")
        app.buttons["Continuer"].tap()

        XCTAssertTrue(app.staticTexts["Où sont vos livres ?"].waitForExistence(timeout: 5))
        XCTAssertNotNil(shown("Plus tard", in: app))
        capture(app, name: "Books")

        let server = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Sur mon serveur")).firstMatch
        server.tap()
        let address = app.textFields["Adresse du serveur"]
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        let connect = app.buttons["Connecter"]
        XCTAssertFalse(connect.isEnabled, "There is no server to connect to yet.")
        // Above the text but in the box around it: one tap there is enough.
        address.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: -6)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        address.typeText("livres.example.com")
        XCTAssertTrue(connect.isEnabled)
        XCTAssertTrue(connect.isHittable, "The keyboard must not cover the button.")
        capture(app, name: "Server")

        app.buttons["Retour"].tap()
        XCTAssertTrue(app.staticTexts["À vos couleurs"].waitForExistence(timeout: 5))
    }

    /// The button on screen: the Library behind may have one of the same name, hidden from VoiceOver but not from here.
    private func shown(_ name: String, in app: XCUIApplication) -> XCUIElement? {
        app.buttons.matching(identifier: name).allElementsBoundByIndex.first(where: \.isHittable)
    }

    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
