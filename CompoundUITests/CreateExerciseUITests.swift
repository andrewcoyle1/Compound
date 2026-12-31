//
//  CreateExerciseUITests.swift
//  CompoundUITests
//

import XCTest

/// Making a custom exercise on its one page, on the mock scenario.
@MainActor
final class CreateExerciseUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testABodyweightExerciseCanBeCreated() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_CREATE_EXERCISE")

        app.type("Pike Push Up", into: "CreateExercise.name")
        app.tap("CreateExercise.bodyweight")
        app.tap("CreateExercise.muscle.Front Delts")
        app.tap("CreateExercise.create")

        app.assertDismissed("CreateExercise.create")
    }
}
