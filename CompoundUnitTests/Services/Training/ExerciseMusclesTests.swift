//
//  ExerciseMusclesTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Changing what an exercise trains, where workouts and plans hold copies of it.
@MainActor
struct ExerciseMusclesTests {

    private func template(_ exercises: [ExerciseModel]) -> WorkoutTemplateModel {
        WorkoutTemplateModel(authorId: "me", name: "Day", exercises: exercises.map { WorkoutTemplateExercise(exercise: $0, setRestTimers: false) })
    }

    @Test("Test Taps Go From Trains To Helps To Neither")
    func testTap() {
        var muscles: [Muscles: MuscleTargetType] = [:]
        muscles.tap(.lats)
        #expect(muscles == [.lats: .primary])
        muscles.tap(.lats)
        #expect(muscles == [.lats: .secondary])
        muscles.tap(.lats)
        #expect(muscles.isEmpty)
    }

    @Test("Test Every Copy Of The Exercise Changes And No Other Does")
    func testCopies() throws {
        let mine = ProgramFixtures.exercise("Mine")
        let other = ProgramFixtures.exercise("Other")
        let muscles: [Muscles: MuscleTargetType] = [.neck: .primary]
        let used = template([mine, other, mine])

        let changed = try #require(used.settingMuscles(muscles, ofExercise: mine.id))
        #expect(changed.exercises.map(\.exercise.muscleGroups) == [muscles, other.muscleGroups, muscles])
        #expect(changed.id == used.id)
        #expect(changed.settingMuscles(muscles, ofExercise: mine.id) == nil)
        #expect(template([other]).settingMuscles(muscles, ofExercise: mine.id) == nil)
    }
}
