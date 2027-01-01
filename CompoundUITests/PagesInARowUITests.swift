//
//  PagesInARowUITests.swift
//  CompoundUITests
//

import XCTest

/// Pages that share the first one's presenter, and so its router. The third once opened under the second,
/// where nobody could see it, and a unit test's router can't tell.
@MainActor
final class PagesInARowUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testPickingTrainingDaysGoesAllTheWay() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_HABIT_OFFER")
        tap(app.buttons["Pick My Days"], in: app)

        tap(app.buttons["In My Own Words"], in: app)
        type("After the dishes", in: app)
        tap(app.buttons["Use These Words"], in: app)
        waitUntilOnTop(button("After the dishes", in: app), "Their own words never came back to the days")

        tap(app.buttons["Next"], in: app)
        waitUntilOnTop(app.buttons["That's My Plan"], "Next never opened the last page")

        tap(app.buttons["In My Own Words"], in: app)
        type("keeps going", in: app)
        tap(app.buttons["Use These Words"], in: app)
        waitUntilOnTop(button("keeps going", in: app), "Their own words never came back to the last page")
        XCTAssertTrue(app.buttons["That's My Plan"].firstMatch.isHittable)
    }

    func testABreakOpensOverWhatsNext() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_BLOCK_DONE")
        tap(app.buttons["See What's Next"], in: app)
        tap(app.buttons["Take a Break First"], in: app)
        waitUntilOnTop(app.staticTexts["Want a break first?"], "The break opened under what's next")
    }

    func testThePlanOpensOverTheBalancesPage() {
        // The one sample far enough from its plan to offer the page, once its half-logged day is let go.
        let app = UITestApp.launch(startScreen: "STARTSCREEN_BALANCE_HALF_LOGGED")
        tap(button("left out", in: app), in: app)
        let beside = button("see it beside what you did", in: app)
        bringUp(beside, in: app)
        tap(beside, in: app)
        tap(app.buttons["Keep My Plan"], in: app)
        waitUntilOnTop(beside, "Keep My Plan never went back to the balance")

        tap(beside, in: app)
        tap(button("Is the plan too much?", in: app), in: app)
        let keep = app.buttons["Keep My Plan"].firstMatch
        waitUntil("Your Plan opened under the balance's page") { !keep.exists || !keep.isHittable }
    }

    // MARK: - Helpers

    private func button(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        let element = element.firstMatch
        waitUntilOnTop(element, "\(element) can't be tapped")
        element.tap()
    }

    private func type(_ words: String, in app: XCUIApplication) {
        // A field that can grow is a text view to some versions of XCTest.
        let view = app.textViews.firstMatch
        let field = view.waitForExistence(timeout: 2) ? view : app.textFields.firstMatch
        app.waitFor(field)
        // It takes the keyboard by itself.
        app.waitFor(app.keyboards.firstMatch)
        field.typeText(words)
    }

    /// Clear of the card at the foot, which would take the tap.
    private func bringUp(_ element: XCUIElement, in app: XCUIApplication) {
        let limit = app.windows.firstMatch.frame.height * 0.7
        app.waitFor(element)
        for _ in 0..<5 where element.frame.midY > limit { app.swipeUp() }
    }

    private func waitUntilOnTop(_ element: XCUIElement, _ failure: String, file: StaticString = #filePath, line: UInt = #line) {
        waitUntil(failure, file: file, line: line) { element.firstMatch.exists && element.firstMatch.isHittable }
    }

    private func waitUntil(_ failure: String, file: StaticString = #filePath, line: UInt = #line, _ condition: @escaping () -> Bool) {
        let deadline = Date().addingTimeInterval(UITestApp.timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail(failure, file: file, line: line)
    }
}
