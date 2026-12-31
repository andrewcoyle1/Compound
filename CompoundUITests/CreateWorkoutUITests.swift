//
//  CreateWorkoutUITests.swift
//  CompoundUITests
//

import XCTest

/// Making a workout on its one page.
@MainActor
final class CreateWorkoutUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func startAdding(_ app: XCUIApplication) {
        app.type("Push Day", into: "CreateWorkout.name")
        app.tap("CreateWorkout.main")
    }

    func testAWorkoutWithTwoExercisesCanBeSaved() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_CREATE_WORKOUT")
        startAdding(app)

        app.pickExercise("Plank")
        app.pickExercise("Push Up")
        app.tap("ExercisesPicker.confirm")
        app.waitFor(app.button("CreateWorkout.exercise.Plank"))
        app.waitFor(app.button("CreateWorkout.exercise.Push Up"))

        app.tap("CreateWorkout.save")
        app.assertDismissed("CreateWorkout.save")
    }

    /// An empty template starts a workout with nothing in it, so there is no Save to press.
    func testThereIsNoSaveWithNoExercises() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_CREATE_WORKOUT")
        app.waitFor(app.button("CreateWorkout.main"))
        XCTAssertFalse(app.button("CreateWorkout.save").exists)
    }

    /// A warm-up count set in an exercise's plan reads on its plate, and two exercises picked
    /// together become one superset carrying its letter.
    func testAWarmupCountAndASupersetShowOnThePlates() {
        let app = UITestApp.launch(startScreen: "STARTSCREEN_CREATE_WORKOUT")
        startAdding(app)

        app.pickExercise("Plank")
        app.pickExercise("Push Up")
        app.tap("ExercisesPicker.confirm")

        app.tap("CreateWorkout.exercise.Plank")
        // Only the value at the row's end opens the menu.
        app.waitFor(app.button("SetTarget.warmupSets")).coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        app.waitFor(app.buttons["2"].firstMatch).tap()
        app.tap("SetTarget.save")
        assertLabel(of: app.button("CreateWorkout.exercise.Plank"), contains: "2 warm-ups")

        app.tap("CreateWorkout.more")
        app.waitFor(app.buttons["Make a Superset"].firstMatch).tap()
        app.tap("CreateWorkout.exercise.Plank")
        app.tap("CreateWorkout.exercise.Push Up")
        app.tap("CreateWorkout.main")

        assertLabel(of: app.button("CreateWorkout.exercise.Plank"), contains: "Superset A")
        assertLabel(of: app.button("CreateWorkout.exercise.Push Up"), contains: "Superset A")
    }

    private func assertLabel(of element: XCUIElement, contains text: String, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: UITestApp.timeout), .completed, "\(element) never read \(text)", file: file, line: line)
    }
}
