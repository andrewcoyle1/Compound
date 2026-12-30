//
//  MachineLevelsTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

/// A machine with only numbers on it: its sets have a level, and never a weight made up for them.
@MainActor
struct MachineLevelsTests {

    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func set(_ index: Int, weight: Double? = nil, level: Int? = nil, isDone: Bool = false) -> WorkoutSetModel {
        var set = WorkoutSetModel(
            id: "s\(index)", authorId: "me", index: index, reps: 10, weightKg: weight, isWarmup: false,
            completedAt: isDone ? now : nil, dateCreated: now
        )
        set.level = level
        return set
    }

    private func exercise(_ sets: [WorkoutSetModel], levels: Int?) -> WorkoutExerciseModel {
        WorkoutExerciseModel(
            id: "e", authorId: "me", templateId: "t", name: "Leg Press", trackingMode: .weightReps, index: 1, sets: sets, levels: levels
        )
    }

    @Test("On a machine with levels an open set loses its weight, and a logged one keeps it")
    func takesLevels() {
        var press = exercise([set(1, weight: 60, isDone: true), set(2, weight: 60)], levels: nil)
        press.levels = 12
        #expect(press.sets[0].weightKg == 60)
        #expect(press.sets[1].weightKg == nil)

        press.sets[1].level = 7
        press.levels = nil
        #expect(press.sets[1].level == nil)
    }

    @Test("Sets by level lift no kilos")
    func noKilos() {
        let press = exercise([set(1, level: 7, isDone: true)], levels: 12)
        let session = WorkoutSessionModel(authorId: "me", name: "Legs", dateCreated: now, endedAt: now, exercises: [press])
        #expect(session.loggedVolumeKg == 0)
        #expect(session.loggedSetCount == 1)
    }

    @Test("A set's tile says its level, and only the number once there are many")
    func tiles() {
        func details(_ count: Int) -> [String?] {
            let press = exercise((1...count).map { set($0, level: 7) }, levels: 12)
            return ActiveWorkout.tiles(for: [press], nowId: nil) { _ in ExerciseUnitPreference(exerciseModelId: "t") }.map(\.detail)
        }
        #expect(details(2) == ["Level 7", "Level 7"])
        #expect(details(6).allSatisfy { $0 == "7" })
    }

    @Test("A drop is a level down and a warm-up half, never below one")
    func pieces() {
        #expect(WorkoutSetModel.dropLevel(from: 7, by: 2) == 5)
        #expect(WorkoutSetModel.dropLevel(from: 1) == 1)
        #expect(WorkoutSetModel.warmupLevel(before: 7) == 3)
        #expect(WorkoutSetModel.warmupLevel(before: 1) == 1)
        #expect(WorkoutSetModel.warmupLevel(before: nil) == nil)
    }

    @Test("A level survives being saved, and one that can't be read costs nothing else")
    func coding() throws {
        let press = exercise([set(1, level: 7, isDone: true)], levels: 12)
        let saved = try JSONEncoder().encode(press)
        let read = try JSONDecoder().decode(WorkoutExerciseModel.self, from: saved)
        #expect(read.levels == 12)
        #expect(read.sets.first?.level == 7)

        let broken = try #require(String(bytes: saved, encoding: .utf8)).replacing("\"level\":7", with: "\"level\":\"seven\"")
        let kept = try JSONDecoder().decode(WorkoutExerciseModel.self, from: Data(broken.utf8))
        #expect(kept.sets.count == 1)
        #expect(kept.sets.first?.level == nil)
    }

    // MARK: - The page

    private func page(_ levels: GymEquipmentBox<Int?>) -> MachineLevelsPresenter {
        MachineLevelsPresenter(
            interactor: GymEquipmentInteractor(),
            router: SpyScreenRouter(),
            delegate: MachineLevelsDelegate(machineName: "Leg Press", levels: levels.binding)
        )
    }

    @Test("Nothing changes until it is saved, and weights come back")
    func saves() {
        let levels = GymEquipmentBox<Int?>(nil)
        let presenter = page(levels)
        #expect(presenter.count == MachineLevels.usual)
        #expect(!presenter.isOn)
        presenter.onStepped(by: 3)
        #expect(levels.value == nil)
        presenter.onSavePressed()
        #expect(levels.value == 15)

        let again = page(levels)
        #expect(again.isOn)
        #expect(again.count == 15)
        again.onHasWeightsPressed()
        #expect(levels.value == nil)
    }

    @Test("The count stays between two and forty")
    func bounds() {
        let presenter = page(GymEquipmentBox<Int?>(nil))
        presenter.onStepped(by: -100)
        #expect(presenter.count == 2)
        presenter.onStepped(by: 100)
        #expect(presenter.count == 40)
    }
}
