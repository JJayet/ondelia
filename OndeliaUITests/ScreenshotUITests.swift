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
        if name.contains("WithChatGPT") { arguments.append("--chatgpt-signed-in") }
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

        XCTAssertTrue(openPlayerFromDetail(), app.debugDescription)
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
        // A week that starts on Sunday has a single bar on that day.
        let month = app.buttons[language == "fr" ? "Mois" : "Month"].firstMatch
        // In a menu at the largest text sizes.
        if !month.exists { app.buttons[language == "fr" ? "Période" : "Period"].firstMatch.tap() }
        month.tap()
        snap("05b-statistics-month")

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
            // In large text the shelf comes back scrolled, with the row under the bar: XCTest still calls it hittable.
            for _ in 0..<5 where row.frame.minY < 120 { app.swipeDown() }
            row.tap()
            XCTAssertTrue(app.buttons[AccessibilityIdentifiers.Player.upNextCloseButton].waitForExistence(timeout: 5))
        }
        snap("07-up-next")
    }

    /// What Ondelia keeps around an audiobook: the Librarian, Want to Read, the recap, "About the Book".
    func testCaptureBookLeftAside() throws {
        libraryTab.tap()
        waitForLibrary()
        snap("10-library-arrival")

        // Tabs of their own on iPad.
        let librarianTab = app.descendants(matching: .any)[AccessibilityIdentifiers.TabBar.librarianTab].firstMatch
        let hasSidebar = librarianTab.exists
        if hasSidebar { librarianTab.tap() } else { app.buttons[AccessibilityIdentifiers.Library.librarianButton].tap() }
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

        for (index, person) in ["character-nemo", "author", "narrator-Camille Rivage"].enumerated() {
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
        app.buttons[AccessibilityIdentifiers.Recap.chaptersTab].tap()
        snap("18-story-so-far")
        goBack()
        scroll(to: recapButton, down: false)
        recapButton.tap()
        snap("19-previously")
        goBack()

        settingsTab.tap()
        // One category at a time beside the list of them, on a large screen.
        let connections = app.buttons[AccessibilityIdentifiers.Settings.category + "connections"]
        if connections.waitForExistence(timeout: 2) { connections.tap() }
        let accountRow = app.buttons[AccessibilityIdentifiers.ChatGPT.accountRow]
        scroll(to: accountRow)
        snap("20-connections")
        accountRow.tap()
        snap("21-chatgpt")
    }

    /// The Librarian once ChatGPT answers for it, from the first yes on.
    func testCaptureLeftAsideWithChatGPT() throws {
        libraryTab.tap()
        waitForLibrary()
        let librarianTab = app.descendants(matching: .any)[AccessibilityIdentifiers.TabBar.librarianTab].firstMatch
        if librarianTab.exists { librarianTab.tap() } else { app.buttons[AccessibilityIdentifiers.Library.librarianButton].tap() }

        // Under the opening question, above what was said since.
        let connectButton = app.buttons[AccessibilityIdentifiers.ChatGPT.connectButton]
        XCTAssertTrue(connectButton.waitForExistence(timeout: 5), app.debugDescription)
        scroll(to: connectButton, down: false)
        connectButton.tap()
        let continueButton = app.buttons[AccessibilityIdentifiers.ChatGPT.continueButton]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5), app.debugDescription)
        snap("22-consent")
        continueButton.tap()
        let gotItButton = app.buttons[AccessibilityIdentifiers.ChatGPT.gotItButton]
        XCTAssertTrue(gotItButton.waitForExistence(timeout: 5), app.debugDescription)
        snap("23-plan-in-use")
        gotItButton.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)[AccessibilityIdentifiers.Librarian.messageField].firstMatch.waitForExistence(timeout: 5)
        )
        snap("24-librarian-chatgpt")

        // Its page hides the tabs on a phone.
        if !settingsTab.exists { goBack() }
        settingsTab.tap()
        // One category at a time beside the list of them, on a large screen.
        let category = app.buttons[AccessibilityIdentifiers.Settings.category + "librarian"]
        if category.waitForExistence(timeout: 2) { category.tap() }
        let toggle = app.switches[AccessibilityIdentifiers.Librarian.settingsToggle].firstMatch
        scroll(to: toggle)
        // Whose plan is used is said here, and nowhere else.
        XCTAssertTrue(app.descendants(matching: .any)[AccessibilityIdentifiers.ChatGPT.usageLink].firstMatch.exists)
        snap("25-settings-librarian")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        snap("26-settings-librarian-off")
        libraryTab.tap()
        snap("27-library-without-librarian")
    }

    /// The first button of the bar may be the sidebar's, on iPad.
    private func goBack() {
        let backButton = app.buttons["BackButton"].firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), app.debugDescription)
        backButton.tap()
    }

    /// Not for its audiobooks: at the largest text sizes, the first is two screens down.
    private func waitForLibrary() {
        let librarian = app.buttons[AccessibilityIdentifiers.Library.librarianButton]
        let librarianTab = app.descendants(matching: .any)[AccessibilityIdentifiers.TabBar.librarianTab].firstMatch
        XCTAssertTrue(librarian.waitForExistence(timeout: 20) || librarianTab.exists, app.debugDescription)
    }

    private func scroll(to element: XCUIElement, down: Bool = true) {
        // Right of the middle: with two columns, that one has the rows.
        let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.72))
        let high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.36))
        for _ in 0..<40 where !(element.exists && element.isHittable) {
            (down ? low : high).press(forDuration: 0.05, thenDragTo: down ? high : low)
        }
    }

    private func snap(_ name: String) {
        // Let transitions settle; a mid-animation frame is not a screenshot.
        Thread.sleep(forTimeInterval: 1.5)
        // iPhone Duo has two screens, and the one that is off comes out black: the lit one weighs more.
        let screenshots = XCUIScreen.screens.map { $0.screenshot() }
        let screenshot = screenshots.max { $0.pngRepresentation.count < $1.pngRepresentation.count }
            ?? XCUIScreen.main.screenshot()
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
