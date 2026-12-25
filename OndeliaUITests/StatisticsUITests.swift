import XCTest

/// The Stats tab: its chart's periods, and the two pages behind its rows.
@MainActor
final class StatisticsUITests: AudiobookUITestCase {
    override var extraLaunchArguments: [String] { ["--reset-state"] }

    private var total: XCUIElement {
        app.descendants(matching: .any)[AccessibilityIdentifiers.Statistics.listeningTotal].firstMatch
    }

    func testPeriodsAndPages() throws {
        statisticsTab.tap()
        XCTAssertTrue(total.waitForExistence(timeout: 5), "On screen instead:\n\(app.debugDescription)")
        XCTAssertTrue(total.label.contains("this week"), "Instead: \(total.label)")

        app.buttons["Month"].tap()
        let goal = app.descendants(matching: .any)
            .matching(identifier: AccessibilityIdentifiers.Statistics.listeningTotal)
            .matching(NSPredicate(format: "label CONTAINS 'out of a goal of'")).firstMatch
        XCTAssertTrue(goal.waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)")

        for (row, title) in [
            (AccessibilityIdentifiers.Statistics.finishedRow, "Books Finished"),
            (AccessibilityIdentifiers.Statistics.yearRow, "Your Year \(Calendar.current.component(.year, from: Date()))")
        ] {
            let button = app.buttons[row]
            for _ in 0..<3 where !button.isHittable { app.swipeUp() }
            button.tap()
            XCTAssertTrue(
                app.navigationBars[title].waitForExistence(timeout: 3), "On screen instead:\n\(app.debugDescription)"
            )
            app.buttons["BackButton"].firstMatch.tap()
        }
    }
}
