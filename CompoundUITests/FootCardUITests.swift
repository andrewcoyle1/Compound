//
//  FootCardUITests.swift
//  CompoundUITests
//

import XCTest

/// The foot card beside the collapsed tab bar, on the real bar: it folds on each tab, its button takes
/// the tap where Apple's other tabs were, and a workout under way keeps it whole.
@MainActor
final class FootCardUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testTheCardFoldsOnEachTabAndComesBack() {
        // The largest size it folds at: the tightest fit, and long enough for every tab to scroll.
        let app = launch("STARTSCREEN_TAB_BAR", arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        for (tab, button) in [("Training", "Start"), ("Nutrition", "Log Meal"), ("Progress", "Look at Your Target"), ("Social", "Start Push Day A")] {
            open(tab, in: app)
            let action = app.waitFor(app.buttons[button].firstMatch)
            XCTAssertFalse(isBesideTheTab(action, in: app), "\(tab): folded before a scroll")

            app.swipeUp()
            waitUntil("\(tab): the card never folded") { self.isBesideTheTab(action, in: app) }
            capture(app, "\(tab) folded")

            // Apple's bar comes back at the top, and one swipe can stop just short of it.
            app.swipeDown()
            app.swipeDown()
            waitUntil("\(tab): the card never came back") { !self.isBesideTheTab(action, in: app) }
        }
    }

    func testTheFoldedLogButtonOpensTheLog() {
        let app = launch("STARTSCREEN_TAB_BAR")
        open("Nutrition", in: app)
        let log = app.waitFor(app.buttons["Log Meal"].firstMatch)
        app.swipeUp()
        waitUntil("The card never folded") { self.isBesideTheTab(log, in: app) }
        // Apple's bar goes on taking touches there for most of a second.
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        // At its place, not through accessibility, which would find it under anything.
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: log.frame.midX, dy: log.frame.midY)).tap()
        app.waitFor(app.textFields["Search or describe"])
        capture(app, "Log opened")
    }

    func testAPageThatOnlyJustScrollsBringsTheCardBack() {
        // In Spanish at this size, Training would fit the screen once the card has folded, and a page
        // that fits can't be scrolled, so the bar would stay collapsed.
        let app = launch("STARTSCREEN_TAB_BAR", arguments: [
            "-AppleLanguages", "(es)", "-AppleLocale", "es_ES", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"
        ])
        open("Entrenamiento", in: app)
        let start = app.waitFor(app.buttons["Empezar"].firstMatch)
        app.swipeUp()
        waitUntil("The card never folded") { self.isBesideTheTab(start, in: app) }
        capture(app, "Folded in Spanish")
        app.swipeDown()
        waitUntil("The card never came back") { !self.isBesideTheTab(start, in: app) }
    }

    func testASearchFoldsIntoTheRowAndRisesToBeTypedIn() {
        for (library, prompt) in [("Workouts", "Search your workouts"), ("Exercises", "Search "), ("History", "Workout or exercise")] {
            let app = launch("STARTSCREEN_TAB_BAR")
            open("Training", in: app)
            let link = app.buttons[library].firstMatch
            app.waitFor(link)
            // It starts out under the card, where it still counts as hittable.
            app.swipeUp()
            waitUntil("\(library): its link stayed under the card") { link.frame.maxY < app.buttons["Start"].firstMatch.frame.minY }
            link.tap()
            let field = app.waitFor(app.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH %@", prompt)).firstMatch)
            // Early in a month there is too little in it to scroll.
            if library == "History" { app.buttons["Month Before"].firstMatch.tap() }
            capture(app, "\(library) whole")
            app.swipeUp()
            waitUntil("\(library): the search never folded") { self.isBesideTheTab(field, in: app) }
            RunLoop.current.run(until: Date().addingTimeInterval(1))
            capture(app, "\(library) folded")

            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: field.frame.midX, dy: field.frame.midY)).tap()
            let keyboard = app.waitFor(app.keyboards.firstMatch)
            waitUntil("\(library): the search stayed under the keyboard") { field.frame.maxY <= keyboard.frame.minY }
            capture(app, "\(library) above the keyboard")
            // This can put the keyboard away, as a hardware one does, and then the search folds again.
            field.typeText("pu")
            XCTAssertEqual(field.value as? String, "pu")
            capture(app, "\(library) typed in")

            app.buttons["Stop Searching"].firstMatch.tap()
            waitUntil("\(library): the search never folded again") { self.isBesideTheTab(field, in: app) }
        }
    }

    func testAWorkoutKeepsTheCardWhole() {
        let app = launch("STARTSCREEN_TAB_ACCESSORY_WORKOUT")
        open("Nutrition", in: app)
        let log = app.waitFor(app.buttons["Log Meal"].firstMatch)
        let before = log.frame.midY
        app.swipeUp()
        waitUntil("The card never settled lower") { log.frame.midY > before + 20 }
        XCTAssertFalse(isBesideTheTab(log, in: app))
        XCTAssertTrue(app.buttons["Photograph a Meal"].firstMatch.exists)
    }

    // MARK: - Helpers

    /// The reminder offers count as already made: they come up over the tab bar.
    static let withoutOffers = ["meal_reminders", "streak_reminder"].flatMap { ["-hasShownReminderOffer_\($0)", "YES"] }

    private func launch(_ startScreen: String, arguments: [String] = []) -> XCUIApplication {
        UITestApp.launch(startScreen: startScreen, arguments: Self.withoutOffers + arguments)
    }

    private func open(_ name: String, in app: XCUIApplication) {
        let tab = app.waitFor(app.tabBars.buttons[name])
        // A tap while Today is still arriving can be lost.
        waitUntil("\(name) never opened") {
            if !tab.isSelected { tab.tap() }
            return tab.isSelected
        }
    }

    /// The collapsed tab's row is within 80 points of the screen's foot; the whole card ends above it.
    private func isBesideTheTab(_ button: XCUIElement, in app: XCUIApplication) -> Bool {
        button.exists && button.frame.midY > app.windows.firstMatch.frame.height - 80
    }

    private func waitUntil(_ failure: String, file: StaticString = #filePath, line: UInt = #line, _ condition: @escaping () -> Bool) {
        let deadline = Date().addingTimeInterval(UITestApp.timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail(failure, file: file, line: line)
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
