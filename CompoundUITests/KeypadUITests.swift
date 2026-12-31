//
//  KeypadUITests.swift
//  CompoundUITests
//

import XCTest

/// The keypad closing, on real screens: it used to end the app, and only a drawn screen shows that.
@MainActor
final class KeypadUITests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    func testSettingEveryFigureOfANewFood() {
        let app = launch("STARTSCREEN_CREATE_FOOD")
        openKeypad(app, with: app.buttons["Calories"])
        for _ in 0..<4 {
            press(app.buttons["2"])
            press(app.buttons["Set"])
        }
        assertClosed(app)
    }

    func testSettingAnAmount() {
        let app = launch("STARTSCREEN_FOOD_AMOUNT")
        openKeypad(app, with: app.buttons.matching(NSPredicate(format: "label == 'Amount'")).firstMatch)
        press(app.buttons["2"])
        press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Set '")).firstMatch)
        assertClosed(app)
    }

    private func launch(_ startScreen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "SIGNED_IN", startScreen]
        app.launch()
        return app
    }

    private func press(_ button: XCUIElement) {
        XCTAssertTrue(button.waitForExistence(timeout: UITestApp.timeout), "\(button) isn't there")
        button.tap()
    }

    /// The first tap after a simulator starts can be lost, so it is tapped again when nothing opened.
    private func openKeypad(_ app: XCUIApplication, with button: XCUIElement) {
        press(button)
        if !app.buttons["2"].waitForExistence(timeout: UITestApp.timeout) { button.tap() }
    }

    private func assertClosed(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["2"].waitForNonExistence(timeout: UITestApp.timeout), "The keypad is still open")
        XCTAssertEqual(app.state, .runningForeground)
    }
}
