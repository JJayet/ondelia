import XCTest

/// "Previously…", on an audiobook left aside for days.
@MainActor
final class RecapUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] {
        ["--reset-state", "--seed-showcase", "--seed-left-aside", "-sync.iCloud", "NO"]
    }

    private func recap(_ identifier: String) -> XCUIElement { app.buttons[identifier].firstMatch }

    private func openBook() {
        libraryTab.tap()
        XCTAssertTrue(audiobookRows.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        let row = audiobookRows.matching(NSPredicate(format: "label CONTAINS 'Twenty Thousand Leagues'")).firstMatch
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .slow) }
        row.tap()
    }

    private func openPage() {
        openBook()
        let button = recap(AccessibilityIdentifiers.Recap.startButton)
        XCTAssertTrue(button.waitForExistence(timeout: 5), app.debugDescription)
        button.tap()
        XCTAssertTrue(recap(AccessibilityIdentifiers.Recap.storyTab).waitForExistence(timeout: 5), app.debugDescription)
    }

    /// On the audiobook's own page, with the audiobook not loaded when the chapter is tapped.
    func testAChapterTappedByMistakeIsUndone() {
        openBook()
        let resume = app.buttons[AccessibilityIdentifiers.Library.resumeButton]
        XCTAssertTrue(resume.waitForExistence(timeout: 5), app.debugDescription)
        let place = resume.label.components(separatedBy: " · ").last ?? ""
        app.buttons[AccessibilityIdentifiers.Library.chaptersRow].tap()
        let chapter = app.buttons.matching(NSPredicate(format: "label CONTAINS 'The Red Sea'")).firstMatch
        XCTAssertTrue(chapter.waitForExistence(timeout: 5), app.debugDescription)
        chapter.tap()

        let back = app.buttons[AccessibilityIdentifiers.Library.undoSeekRow]
        XCTAssertTrue(back.waitForExistence(timeout: 5), app.debugDescription)
        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 3), app.debugDescription)
        // It plays on from there, so the button says Pause until it is stopped.
        resume.tap()
        XCTAssertTrue(resume.label.hasSuffix(place), "\(resume.label), not \(place)")
    }

    func testTabsAndTheWayBack() {
        openPage()
        recap(AccessibilityIdentifiers.Recap.chaptersTab).tap()
        XCTAssertTrue(app.staticTexts["The Red Sea"].firstMatch.waitForExistence(timeout: 3), app.debugDescription)
        recap(AccessibilityIdentifiers.Recap.peopleTab).tap()
        XCTAssertTrue(recap(AccessibilityIdentifiers.Recap.questionButton).waitForExistence(timeout: 3), app.debugDescription)
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(recap(AccessibilityIdentifiers.Recap.startButton).waitForExistence(timeout: 3), app.debugDescription)
    }

    /// A question the story left open unfolds on its steps, and a step leads to the note it comes from.
    func testAPlotlineLeadsToItsChapters() {
        openPage()
        recap(AccessibilityIdentifiers.Recap.plotTab).tap()
        let plotline = app.buttons.matching(identifier: AccessibilityIdentifiers.Recap.plotline)
            .matching(NSPredicate(format: "label CONTAINS 'Will Ned Land manage to escape?'")).firstMatch
        XCTAssertTrue(plotline.waitForExistence(timeout: 3), app.debugDescription)
        plotline.tap()
        let step = app.buttons.matching(NSPredicate(format: "label CONTAINS 'harpoons a dugong'")).firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 3), app.debugDescription)
        step.tap()
        // The note on "Arabian Tunnel", among those of the other chapters.
        let note = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'takes the helm himself'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 3), app.debugDescription)
        XCTAssertTrue(note.isSelected, app.debugDescription)
    }

    /// From its row, the page is there to read: it opens on the story and says nothing.
    func testTheRowOpensTheStoryWithoutTheVoice() {
        openBook()
        let row = recap(AccessibilityIdentifiers.Recap.notesRow)
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .slow) }
        row.tap()
        let storyTab = recap(AccessibilityIdentifiers.Recap.storyTab)
        XCTAssertTrue(storyTab.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(storyTab.isSelected, app.debugDescription)
        let voice = recap(AccessibilityIdentifiers.Recap.playPauseButton)
        let speaks = expectation(for: NSPredicate(format: "label == 'Pause the Summary'"), evaluatedWith: voice)
        speaks.isInverted = true
        wait(for: [speaks], timeout: 3)
        XCTAssertEqual(voice.label, "Listen to the Summary")
    }

    /// From the corner of the player: the page opens on what was picked, and closing it leads back.
    func testThePlayerOpensTheSummary() {
        openBook()
        XCTAssertTrue(openPlayerFromDetail(), app.debugDescription)
        let menu = app.buttons[AccessibilityIdentifiers.Player.recapButton]
        XCTAssertTrue(menu.waitForExistence(timeout: 5), app.debugDescription)
        menu.tap()
        let plotlines = app.buttons["Plotlines"].firstMatch
        XCTAssertTrue(plotlines.waitForExistence(timeout: 3), app.debugDescription)
        plotlines.tap()
        let tab = recap(AccessibilityIdentifiers.Recap.plotTab)
        XCTAssertTrue(tab.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(tab.isSelected, app.debugDescription)
        recap(AccessibilityIdentifiers.Recap.closeButton).tap()
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 5), app.debugDescription)
    }

    /// A question is asked over the player itself, and closing it leads back there.
    func testThePlayerAsksAQuestion() {
        openBook()
        XCTAssertTrue(openPlayerFromDetail(), app.debugDescription)
        let menu = app.buttons[AccessibilityIdentifiers.Player.recapButton]
        XCTAssertTrue(menu.waitForExistence(timeout: 5), app.debugDescription)
        menu.tap()
        let question = app.buttons["Ask a Question"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 3), app.debugDescription)
        question.tap()
        let close = recap(AccessibilityIdentifiers.Recap.questionCloseButton)
        XCTAssertTrue(close.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(recap(AccessibilityIdentifiers.Recap.storyTab).exists, app.debugDescription)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 5), app.debugDescription)
    }

    /// Over the player, the page once took itself for off screen, and went away under the listener's finger.
    func testTheAudiobookWaitsForWhoeverReadsThePage() {
        openPage()
        recap(AccessibilityIdentifiers.Recap.skipButton).tap()
        let again = app.buttons[AccessibilityIdentifiers.Player.replayRecapRow]
        XCTAssertTrue(again.waitForExistence(timeout: 5), app.debugDescription)
        again.tap()

        let sentence = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'He took the helm'")).firstMatch
        XCTAssertTrue(sentence.waitForExistence(timeout: 5), app.debugDescription)
        sentence.tap()
        let peopleTab = recap(AccessibilityIdentifiers.Recap.peopleTab)
        peopleTab.tap()
        // Two sentences are left to say, seven seconds or so.
        XCTAssertFalse(peopleTab.waitForNonExistence(timeout: 14), app.debugDescription)

        recap(AccessibilityIdentifiers.Recap.closeButton).tap()
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 5), app.debugDescription)
    }
}
