//
//  OnboardingUITests.swift
//  CompoundUITests
//

import XCTest

/// A brand-new user goes from the first screen to the app on the mock scenario: give permission, pick what to do first,
/// and in.
@MainActor
final class OnboardingUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testANewUserIsStraightIn() {
        let app = UITestApp.launchNewUser()
        app.waitFor(app.element("DataPermission.adult")).tap()
        app.waitFor(app.element("DataPermission.health")).tap()
        app.waitFor(app.element("DataPermission.continue")).tap()
        app.waitFor(app.element("Welcome.look")).tap()
        app.waitFor(app.button("GetStartedButton")).tap()
        app.waitFor(app.tabBars.firstMatch)
        app.waitFor(app.element("SetUp.you"))
    }
}
