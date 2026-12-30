//
//  CreateMesocycleUITests.swift
//  CompoundUITests
//

import XCTest

/// A new plan from nothing: a day, an exercise, save.
@MainActor
final class CreateMesocycleUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func reachTheDesignStep(_ app: XCUIApplication) {
        app.tap("CreateProgram.nothing")
    }

    func testAMesocycleWithOneWorkoutDayCanBeSaved() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_CREATE_PROGRAM")
        reachTheDesignStep(app)

        XCTAssertFalse(app.waitFor(app.button("ProgramDesign.activate")).isEnabled)

        app.tap("ProgramDesign.day.1")
        app.tap("PlanWorkout.main")
        app.tap("ExerciseList.Plank")
        app.tap("ExercisesPicker.confirm")

        app.waitFor(app.navigationBars.buttons.firstMatch).tap()
        app.tap("ProgramDesign.more")
        app.tap("Save Without Starting")
        app.assertDismissed("ProgramDesign.activate")
    }

    func testTheFirstScreenCanBeClosed() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_CREATE_PROGRAM")

        app.tap("CreateProgram.close")
        app.assertDismissed("CreateProgram.nothing")
    }

    func testBackFromThePlanReturnsToWhereItStartedFrom() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_CREATE_PROGRAM")
        reachTheDesignStep(app)

        app.waitFor(app.navigationBars.buttons.firstMatch).tap()

        XCTAssertTrue(app.waitFor(app.button("CreateProgram.nothing")).exists)
    }
}
