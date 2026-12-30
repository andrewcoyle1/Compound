//
//  OptionalValueSaveTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Clearing an optional value on a workout, template, training block, meal, recipe or exercise. The
/// merge save skipped it, so the old value came back on the next sync.
@MainActor
struct OptionalValueSaveTests {

    private let date = Date(timeIntervalSince1970: 1_772_000_000)

    private func save<T: DataSyncModelProtocol>(_ edited: T, over stored: T) async throws -> T {
        try await FirestoreSaveSemantics.apply(edited, onto: stored)
    }

    private func session(notes: String? = nil, likes: [String] = []) -> WorkoutSessionModel {
        WorkoutSessionModel(id: "session", authorId: "user-1", name: "Upper", dateCreated: date, notes: notes, exercises: [], likedByUserIds: likes)
    }

    @Test("Test Clearing A Workout's Notes Removes Them")
    func testWorkoutNotes() async throws {
        #expect(try await save(session(), over: session(notes: "Felt heavy")).notes == nil)
    }

    /// These arrive after the session was read here, so a save must not take them away.
    @Test("Test Saving A Workout Keeps What Others Added To It")
    func testWorkoutKeepsLikesAndStamps() async throws {
        var stored = session(likes: ["friend"])
        stored.stravaActivityId = 42
        stored.weekStreakCount = 3

        let saved = try await save(session(notes: "Edited"), over: stored)

        #expect(saved.likedByUserIds == ["friend"])
        #expect(saved.stravaActivityId == 42)
        #expect(saved.weekStreakCount == 3)
        #expect(saved.notes == "Edited")
    }

    @Test("Test Clearing A Template's Description And Gym Removes Them")
    func testTemplate() async throws {
        let stored = WorkoutTemplateModel(id: "template", authorId: "user-1", name: "Push", description: "Heavy", gymProfileId: "gym", dateCreated: date)
        let saved = try await save(WorkoutTemplateModel(id: "template", authorId: "user-1", name: "Push", dateCreated: date), over: stored)

        #expect(saved.description == nil)
        #expect(saved.gymProfileId == nil)
    }

    /// Left behind, it skipped the first weeks of the next block.
    @Test("Test Moving To The Next Block Clears The Week The Last One Was Joined At")
    func testMacrocycle() async throws {
        let stored = Macrocycle(id: "plan", authorId: "user-1", name: "Year", mesocycleIds: ["a", "b"], startMicrocycleIndex: 2)
        var moved = stored
        moved.mesocycleIndex = 1
        moved.startMicrocycleIndex = nil

        #expect(try await save(moved, over: stored).startMicrocycleIndex == nil)
    }

    @Test("Test Clearing A Meal's Notes Removes Them")
    func testMealNotes() async throws {
        let stored = MealLogModel(mealId: "meal", authorId: "user-1", dayKey: "2026-12-30", date: date, items: [], notes: "Eaten out")
        var cleared = stored
        cleared.notes = nil

        #expect(try await save(cleared, over: stored).notes == nil)
    }

    @Test("Test Clearing A Recipe's Details Removes Them And Keeps Its Counts")
    func testRecipe() async throws {
        let stored = RecipeTemplateModel(id: "recipe", authorId: "user-1", name: "Chili", description: "Mild", dateCreated: date, dateModified: date, clickCount: 7, prepTimeMins: 20)
        let cleared = RecipeTemplateModel(id: "recipe", authorId: "user-1", name: "Chili", dateCreated: date, dateModified: date, clickCount: nil)

        let saved = try await save(cleared, over: stored)

        #expect(saved.description == nil)
        #expect(saved.prepTimeMins == nil)
        #expect(saved.clickCount == 7)
    }

    @Test("Test Taking A Muscle Off An Exercise Removes It")
    func testExerciseMuscles() async throws {
        let stored = ExerciseModel(
            id: "exercise", authorId: "user-1", name: "Row", trackableMetrics: [], type: nil, laterality: nil,
            muscleGroups: [.lats: .primary, .biceps: .secondary], isBodyweight: false,
            rangeOfMotion: 0, stability: 0, bodyWeightContribution: 0, alternateNames: []
        )
        var edited = stored
        edited.muscleGroups = [.lats: .primary]

        #expect(try await save(edited, over: stored).muscleGroups == [.lats: .primary])
    }
}
