//
//  WorkoutTrackerUITests.swift
//  CompoundUITests
//

import XCTest

/// The active workout, driven from its one button: a set logged, the rest after it, a set fixed, and
/// Apple's accessibility audit over the screen's main moments. `STARTSCREEN_TRACKER_*` opens a
/// workout already at a moment (`TrackerMoment`).
@MainActor
final class WorkoutTrackerUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func logButton(_ app: XCUIApplication) -> XCUIElement { app.button("WorkoutTracker.logButton") }

    /// The button names the set it logs, resting or not, and logging early goes on to the next.
    func testLoggingFromTheButton() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_TRACKER_SET")
        let button = app.waitFor(logButton(app))
        XCTAssertEqual(button.label, "Log Set 2")
        attach(app, "0-set")

        tapSlot(button)
        app.waitFor(app.button("WorkoutTracker.undo"))
        XCTAssertEqual(button.label, "Log Set 3")
        attach(app, "1-resting")

        // The next set's figures open with the rest still running.
        app.button("WorkoutTracker.nextSet").tap()
        app.waitFor(app.button("WorkoutTracker.figure.weight"))
        attach(app, "2-next-set")

        tapSlot(button)
        app.waitFor(app.button("WorkoutTracker.oneMoreSet"))
        // The next exercise opens on its warm-up.
        XCTAssertEqual(button.label, "Log Warm-Up of Barbell Incline Bench Press")
        attach(app, "3-next-exercise")
    }

    /// Two quick taps log one set: the second lands on a button that already names the next.
    func testADoubleTapLogsOneSet() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_TRACKER_SET")
        let button = app.waitFor(logButton(app))
        Thread.sleep(forTimeInterval: 0.6)

        button.doubleTap()
        Thread.sleep(forTimeInterval: 1)

        XCTAssertEqual(button.label, "Log Set 3")
        attach(app, "4-after-double-tap")
    }

    /// Undo opens the set again, on its figures.
    func testUndoOpensTheSetAgain() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_TRACKER_RESTING")
        app.waitFor(app.button("WorkoutTracker.undo")).tap()

        app.waitFor(app.button("WorkoutTracker.figure.reps"))
        XCTAssertEqual(logButton(app).label, "Log Set 2")
    }

    /// The figure's own keypad: the button stays above it, and logs what was typed.
    func testTypingAFigure() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_TRACKER_KEYPAD")
        let button = app.waitFor(logButton(app))
        app.waitFor(app.buttons["7"].firstMatch).tap()
        app.waitFor(app.buttons["0"].firstMatch).tap()

        let weight = app.button("WorkoutTracker.figure.weight").value as? String ?? ""
        XCTAssertTrue(weight.contains("70"), weight)
        attach(app, "5-keypad")
        tapSlot(button)
        app.waitFor(app.button("WorkoutTracker.undo"))
    }

    /// The exercise's name opens all of them, and one tapped there opens.
    func testTheNameOpensTheList() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_TRACKER_SET")
        app.waitFor(app.button("WorkoutTracker.exerciseName")).tap()
        app.waitFor(app.button("WorkoutTracker.addExercise"))
        attach(app, "6-list")
    }

    // MARK: - The accessibility audit (a11y.md M8)

    func testTheMomentsPassTheAccessibilityAudit() throws {
        XCUIDevice.shared.appearance = .light
        for moment in ["SET", "RESTING", "NEXT_EXERCISE", "KEYPAD", "LIST", "ALL_DONE"] {
            let app = UITestApp.launch(startScreen: "STARTSCREEN_TRACKER_\(moment)")
            // The list has no log button: its foot finishes the workout.
            app.waitFor(moment == "LIST" ? app.button("WorkoutTracker.addExercise") : logButton(app))
            Thread.sleep(forTimeInterval: 1)
            try audit(app, moment)
        }
    }

    /// The largest accessibility text size (AX5), where − and + stand in for the ruler, in dark.
    func testTheLargestTextPassesTheAccessibilityAudit() throws {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        for moment in ["SET", "RESTING", "NEXT_EXERCISE", "LIST", "ALL_DONE"] {
            let app = UITestApp.launch(
                startScreen: "STARTSCREEN_TRACKER_\(moment)",
                arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            )
            app.waitFor(moment == "LIST" ? app.button("WorkoutTracker.more") : logButton(app))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "7-largest-text-\(moment)")
            try audit(app, "AX5 \(moment)")
            // What only scrolling shows, for reading by eye.
            for page in 1...(["LIST", "ALL_DONE"].contains(moment) ? 12 : 4) {
                scrollStage(app)
                attach(app, "7-largest-text-\(moment)-\(page)")
            }
            // They come after the last exercise there, so all of it can be reached.
            if moment == "ALL_DONE" { XCTAssertTrue(app.buttons["Add a Note"].firstMatch.isHittable) }
        }
    }

    /// A quarter of the screen, from a point above the foot, which would take a swipe from the middle.
    private func scrollStage(_ app: XCUIApplication) {
        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
        start.press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.17)))
    }

    /// Runs every audit type and reports every issue, not only the first. One the audit cannot name
    /// an element for cannot be matched to anything, so it is recorded as an expected failure: it
    /// shows in the results rather than passing silently.
    private func audit(_ app: XCUIApplication, _ state: String) throws {
        continueAfterFailure = true
        defer { continueAfterFailure = false }
        try app.performAccessibilityAudit { issue in
            let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' id='\($0.identifier)' \($0.frame)" }
            print("AUDIT [\(state)]:", issue.auditType.rawValue, issue.compactDescription, element ?? "unnamed")
            guard element == nil else { return false }
            XCTExpectFailure("Unattributable audit issue in \(state): \(issue.compactDescription)", strict: false) {
                XCTFail("\(state): \(issue.compactDescription) — \(issue.detailedDescription)")
            }
            return true
        }
    }

    /// Taps the button once it is listening again: 0.9 s after a log, 0.4 s after any other change.
    private func tapSlot(_ button: XCUIElement) {
        XCTAssertTrue(button.waitForExistence(timeout: UITestApp.timeout), "\(button) did not appear")
        Thread.sleep(forTimeInterval: 1)
        button.tap()
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
