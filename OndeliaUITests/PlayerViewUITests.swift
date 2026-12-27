//
//  PlayerViewUITests.swift
//  IsoraUITests
//
//  Created for Phase 3 Advanced UI Testing
//

import XCTest

/// `--reset-state` so each player test starts from the seeded library alone.
@MainActor
class PlayerViewUITestCase: AudiobookUITestCase {
    override var extraLaunchArguments: [String] { ["--reset-state"] }
}

final class PlayerViewUITests: PlayerViewUITestCase {

    // MARK: - Player Interface Interaction Tests
    
    func testPlayerBasicControls() throws {
        try navigateToPlayer()
        
        // Test play/pause functionality
        let playPauseButton = app.buttons[AccessibilityIdentifiers.Player.playPauseButton]
        XCTAssertTrue(playPauseButton.exists, "Play/pause button should exist")
        
        // Initially should be playing (auto-play feature)
        XCTAssertEqual(playPauseButton.label, "Pause", "Should be playing initially")
        
        // Tap to pause
        playPauseButton.tap()
        XCTAssertEqual(playPauseButton.label, "Play", "Should be paused after tap")
        
        // Tap to play again
        playPauseButton.tap()
        XCTAssertEqual(playPauseButton.label, "Pause", "Should be playing after second tap")
    }
    
    func testPlayerSkipControls() throws {
        try navigateToPlayer()
        
        let skipBackwardButton = app.buttons[AccessibilityIdentifiers.Player.skipBackwardButton]
        let skipForwardButton = app.buttons[AccessibilityIdentifiers.Player.skipForwardButton]
        
        XCTAssertTrue(skipBackwardButton.exists, "Skip backward button should exist")
        XCTAssertTrue(skipForwardButton.exists, "Skip forward button should exist")
        
        // Test skip functionality (buttons should be tappable)
        XCTAssertTrue(skipBackwardButton.isEnabled, "Skip backward should be enabled")
        XCTAssertTrue(skipForwardButton.isEnabled, "Skip forward should be enabled")
        
        skipBackwardButton.tap()
        skipForwardButton.tap()
        
        // Verify buttons still work after interaction
        XCTAssertTrue(skipBackwardButton.isEnabled, "Skip backward should remain enabled")
        XCTAssertTrue(skipForwardButton.isEnabled, "Skip forward should remain enabled")
    }
    
    func testPlayerProgressSliderInteraction() throws {
        try navigateToPlayer()

        let progressSlider = app.sliders[AccessibilityIdentifiers.Player.progressSlider]
        XCTAssertTrue(progressSlider.exists, "Progress slider should exist")

        let initialValue = progressSlider.value as? String
        XCTAssertNotNil(initialValue, "Progress slider should report a position")

        // Driven by coordinate rather than `adjust(toNormalizedSliderPosition:)`: the bar is a
        // custom control behind an accessibility representation, and a tap on it is the seek a
        // finger actually performs.
        progressSlider.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()

        sleep(1)

        XCTAssertNotEqual(initialValue, progressSlider.value as? String, "Seeking should move the reported position")
    }
    
    func testPlayerSpeedControl() throws {
        try navigateToPlayer()
        
        let speedControl = app.buttons[AccessibilityIdentifiers.Player.speedControl]
        XCTAssertTrue(speedControl.exists, "Speed control should exist")
        
        // The chip's text reaches VoiceOver as the control's value, the label naming the control.
        XCTAssertEqual(speedControl.value as? String, "1x", "Initial speed should be 1x")
        
        // The control is a menu, not a cycling button: tapping opens it and a rate is picked.
        speedControl.tap()
        let fasterRate = app.buttons["1.5x"]
        XCTAssertTrue(fasterRate.waitForExistence(timeout: 2), "Speed menu should list the rates")
        fasterRate.tap()

        XCTAssertEqual(speedControl.value as? String, "1.5x", "Speed should follow the chosen rate")
    }
    
    // MARK: - Closing

    /// The controls fill the lower half of the player: a swipe that sets off on one closes it
    /// like any other, and does not press, pause or seek on the way.
    func testSwipeDownClosesFromTheControls() throws {
        try navigateToPlayer()
        let playPause = app.buttons[AccessibilityIdentifiers.Player.playPauseButton]
        let mini = app.otherElements[AccessibilityIdentifiers.MiniPlayer.container]
        let miniPlayPause = app.buttons[AccessibilityIdentifiers.MiniPlayer.playPauseButton]
        let controls = [
            app.sliders[AccessibilityIdentifiers.Player.progressSlider],
            app.buttons[AccessibilityIdentifiers.Player.chaptersButton],
            playPause,
            app.buttons[AccessibilityIdentifiers.Player.skipForwardButton],
            app.buttons[AccessibilityIdentifiers.Player.speedControl]
        ]

        for control in controls {
            XCTAssertTrue(control.waitForExistence(timeout: 5), app.debugDescription)
            let start = control.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            // Let go on the move: a finger that stops first has changed its mind.
            start.press(
                forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 110)),
                withVelocity: .fast, thenHoldForDuration: 0
            )

            XCTAssertTrue(playPause.waitForNonExistence(timeout: 3), "Still open after a swipe from \(control)")
            XCTAssertTrue(mini.waitForExistence(timeout: 3), app.debugDescription)
            XCTAssertEqual(miniPlayPause.label, "Pause", "The swipe from \(control) stopped the playback")
            mini.tap()
        }
    }

    // MARK: - Mini-Player Functionality Tests
    
    func testMiniPlayerExpandCollapse() throws {
        try navigateToPlayer()
        
        // Swipe down to minimize
        app.swipeDown()

        // The book's page has its own pause button; the mini player is for everywhere else.
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 3))
        settingsTab.tap()

        // Should show mini player
        let miniPlayerContainer = app.otherElements[AccessibilityIdentifiers.MiniPlayer.container]
        XCTAssertTrue(miniPlayerContainer.waitForExistence(timeout: 2), "Mini player should appear")
        
        let miniPlayPause = app.buttons[AccessibilityIdentifiers.MiniPlayer.playPauseButton]
        XCTAssertTrue(miniPlayPause.exists, "Mini player play/pause should exist")
        
        // Tap mini player to expand
        miniPlayerContainer.tap()
        
        // Should return to full player
        let fullPlayerButton = app.buttons[AccessibilityIdentifiers.Player.playPauseButton]
        XCTAssertTrue(fullPlayerButton.waitForExistence(timeout: 2), "Should return to full player")
    }
}
