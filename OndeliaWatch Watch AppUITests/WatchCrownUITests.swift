import XCTest

/// The Crown moves the playback, whatever was touched before, and the way back takes the title's place.
final class WatchCrownUITests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["--uitesting", "--seed-showcase", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let row = app.cells.containing(NSPredicate(format: "label CONTAINS 'Hail Mary'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), app.debugDescription)
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Skip Forward"].waitForExistence(timeout: 10), app.debugDescription)
        // Until the audio is loaded there is nothing to move.
        let isLoaded = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: app.buttons["Skip Forward"])
        await fulfillment(of: [isLoaded], timeout: 20)
    }

    @MainActor
    func testFirstTurnMovesThePositionAndUndoGoesBack() {
        let start = position
        turn()
        XCTAssertNotEqual(position, start, "The first turn after opening moves the playback")
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 3))
        XCTAssertEqual(position, start)
        turn()
    }

    /// The way back shows after a move of 10 seconds or more: what plays meanwhile does not make it show.
    @MainActor
    func testTurnAfterPlayAndAfterASwipe() {
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        turn()
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 3))
        app.swipeUp()
        XCTAssertTrue(app.buttons["Sleep Timer"].isHittable, "A swipe still reaches the chips")
        turn()
    }

    @MainActor
    func testTurnAfterASheet() {
        app.swipeUp()
        app.buttons["Sleep Timer"].tap()
        let off = app.buttons["Off"].firstMatch
        XCTAssertTrue(off.waitForExistence(timeout: 5))
        // Chosen, it closes the sheet.
        off.tap()
        XCTAssertTrue(off.waitForNonExistence(timeout: 5))
        turn()
    }

    /// "46 minutes, 48 seconds elapsed, …", as VoiceOver says it.
    @MainActor
    private var position: String {
        app.descendants(matching: .any)["Playback position"].firstMatch.value as? String ?? ""
    }

    @MainActor
    private var undo: XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back to'")).firstMatch }

    /// Back by about three minutes, until the way back shows: the player is told once the Crown rests.
    @MainActor
    private func turn() {
        XCUIDevice.shared.rotateDigitalCrown(delta: -2)
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "The Crown moved nothing. On screen:\n\(app.debugDescription)")
    }
}
