import XCTest

/// Walks the screens the App Store listing shows and attaches one screenshot per screen.
/// Not a test of anything; `scripts/screenshots.sh` runs it per device and language and
/// exports the attachments.
final class ScreenshotUITests: AudiobookUITestCase {
    override var language: String { ProcessInfo.processInfo.environment["SCREENSHOT_LANGUAGE"] ?? "en" }
    override var extraLaunchArguments: [String] {
        // iCloud off: the store must be local so the seed is what the screen shows.
        var arguments = ["--reset-state", "--seed-showcase", "-sync.iCloud", "NO"]
        if name.contains("LeftAside") { arguments.append("--seed-left-aside") }
        if ProcessInfo.processInfo.environment["SCREENSHOT_DARK"] == "1" { arguments += ["-selectedTheme", "2"] }
        // Streamed books are only on the shelf with their server; the last value of a key wins.
        if extraLaunchEnvironment["SHOWCASE_SERVER"]?.isEmpty == false { arguments += ["-audiobookshelf.showInLibrary", "YES"] }
        return arguments
    }
    /// The AudiobookShelf account whose collections make the shelf, when `screenshots.sh` has one.
    override var extraLaunchEnvironment: [String: String] {
        ProcessInfo.processInfo.environment.filter { $0.key.hasPrefix("SHOWCASE_") }
    }

    /// App Store iPad shots are landscape: the sidebar and the two columns are the point there.
    override func setUp() async throws {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        try await super.setUp()
    }

    func testCaptureScreens() throws {
        libraryTab.tap()
        // A server shelf streams in its covers and chapters first.
        XCTAssertTrue(audiobookRows.firstMatch.waitForExistence(timeout: 60))
        snap("01-library")

        audiobookRows.firstMatch.tap()
        XCTAssertTrue(app.buttons[AccessibilityIdentifiers.Library.resumeButton].waitForExistence(timeout: 5))
        snap("02-book-detail")
        app.swipeUp()
        snap("02b-book-detail-scrolled")
        app.swipeDown()

        XCTAssertTrue(openPlayerFromDetail())
        snap("03-player")

        // Beside the controls on iPad, a sheet elsewhere.
        let chaptersButton = app.buttons[AccessibilityIdentifiers.Player.chaptersButton]
        if chaptersButton.exists {
            chaptersButton.tap()
            snap("04-chapters")
            let closeButton = app.buttons[AccessibilityIdentifiers.Player.contentsCloseButton]
            if closeButton.waitForExistence(timeout: 2) { closeButton.tap() }
        }
        app.buttons[AccessibilityIdentifiers.Player.closeButton].tap()
        XCTAssertTrue(statisticsTab.waitForExistence(timeout: 5))

        statisticsTab.tap()
        snap("05-statistics")

        settingsTab.tap()
        snap("06-settings")

        // A tab of its own on iPad, a row of the Library elsewhere.
        let upNextTab = app.descendants(matching: .any)[AccessibilityIdentifiers.TabBar.upNextTab].firstMatch
        if upNextTab.exists {
            upNextTab.tap()
        } else {
            libraryTab.tap()
            // The Library is still on the audiobook's page: a second tap goes back to the shelf.
            let row = app.buttons[AccessibilityIdentifiers.Library.upNextRow]
            if !row.waitForExistence(timeout: 2) { libraryTab.tap() }
            XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
            row.tap()
        }
        snap("07-up-next")
    }

    /// What Ondelia keeps around an audiobook: the Librarian, Want to Read, the recap, "About the Book".
    func testCaptureBookLeftAside() throws {
        libraryTab.tap()
        let librarianRow = app.buttons[AccessibilityIdentifiers.Library.librarianRow]
        XCTAssertTrue(librarianRow.waitForExistence(timeout: 20), app.debugDescription)
        snap("10-library-arrival")

        // Tabs of their own on iPad.
        let librarianTab = app.descendants(matching: .any)[AccessibilityIdentifiers.TabBar.librarianTab].firstMatch
        let hasSidebar = librarianTab.exists
        if hasSidebar { librarianTab.tap() } else { librarianRow.tap() }
        snap("11-librarian")
        if hasSidebar {
            app.descendants(matching: .any)[AccessibilityIdentifiers.TabBar.wantToReadTab].firstMatch.tap()
        } else {
            goBack()
            let segment = app.buttons[AccessibilityIdentifiers.WantToRead.segment]
            scroll(to: segment)
            segment.tap()
        }
        snap("12-want-to-read")

        if hasSidebar { libraryTab.tap() } else { app.buttons[language == "fr" ? "Livres" : "Books"].firstMatch.tap() }
        let title = language == "fr" ? "Vingt mille lieues" : "Twenty Thousand Leagues"
        let row = audiobookRows.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        scroll(to: row)
        row.tap()
        let recapButton = app.buttons[AccessibilityIdentifiers.Recap.startButton]
        XCTAssertTrue(recapButton.waitForExistence(timeout: 5), app.debugDescription)
        snap("13-book")

        for (index, person) in ["character-nemo", "author"].enumerated() {
            let personRow = app.buttons[AccessibilityIdentifiers.Tidbits.personRow(person)]
            scroll(to: personRow)
            if index == 0 { snap("14-about-the-book") }
            personRow.tap()
            snap("\(15 + index)-\(person)")
            app.buttons[AccessibilityIdentifiers.Tidbits.closeButton].tap()
        }

        let notesRow = app.buttons[AccessibilityIdentifiers.Recap.notesRow]
        scroll(to: notesRow, down: false)
        notesRow.tap()
        snap("17-story-so-far")
        goBack()
        scroll(to: recapButton, down: false)
        recapButton.tap()
        snap("18-previously")
        // Beside the audiobook on a large screen, a screen of its own elsewhere.
        let closeButton = app.buttons[AccessibilityIdentifiers.Recap.closeButton]
        if closeButton.exists { closeButton.tap() }

        settingsTab.tap()
        let accountRow = app.buttons[AccessibilityIdentifiers.ChatGPT.accountRow]
        scroll(to: accountRow)
        snap("19-connections")
        accountRow.tap()
        snap("20-chatgpt")
    }

    private func goBack() { app.navigationBars.buttons.element(boundBy: 0).tap() }

    private func scroll(to element: XCUIElement, down: Bool = true) {
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            if down { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) }
        }
    }

    private func snap(_ name: String) {
        // Let transitions settle; a mid-animation frame is not a screenshot.
        Thread.sleep(forTimeInterval: 1.5)
        let screenshot = XCUIScreen.main.screenshot()
        // On disk at once when a folder is given, so a run cut short leaves what it took.
        if let folder = ProcessInfo.processInfo.environment["SCREENSHOT_FOLDER"] {
            try? screenshot.pngRepresentation.write(to: URL(filePath: folder).appending(path: "\(name).png"))
        }
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
