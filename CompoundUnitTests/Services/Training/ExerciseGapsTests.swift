//
//  ExerciseGapsTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

/// Exercises of the person's own that say nothing but a name, and filling them in from the library.
@MainActor
struct ExerciseGapsTests {

    private let filler = ExerciseFiller(library: PrebuiltSeedData.exercises)

    private func blank(_ name: String) -> ExerciseModel {
        ExerciseModel(
            id: name, authorId: "me", name: name, trackableMetrics: [.weight, .reps], type: nil, laterality: nil, muscleGroups: [:],
            isBodyweight: false, rangeOfMotion: 0, stability: 0, bodyWeightContribution: 0, alternateNames: []
        )
    }

    @Test func noBuiltInExerciseHasBlanks() {
        let blanks = PrebuiltSeedData.exercises.filter { !$0.gaps.isEmpty }.map(\.name)
        #expect(blanks.isEmpty, "\(blanks)")
        #expect(PrebuiltSeedData.exercises.allSatisfy { $0.type != nil && !($0.description ?? "").isEmpty })
    }

    /// What older imports left blank is in the library now, but for what needs no equipment.
    @Test func everyNameOldImportsLeftBlankCanBeFilledIn() {
        let unfilled = ProgramExerciseCoverageTests.formerlyUnmatched.filter { filler.source(for: blank($0)) == nil }
        #expect(unfilled.isEmpty, "\(unfilled)")
    }

    @Test func fillingInKeepsWhatIsSaid() throws {
        var mine = blank("Cable Crossover Ladder")
        mine.muscleGroups = [.serratus: .primary]
        mine.stability = 1
        #expect(mine.gaps == [.equipment])
        let source = try #require(filler.source(for: mine))
        let filled = mine.filled(from: source)
        #expect(filled.gaps.isEmpty)
        #expect(filled.muscleGroups == mine.muscleGroups)
        #expect(filled.stability == 1)
        #expect(filled.rangeOfMotion == source.rangeOfMotion)
        #expect(filled.equipmentVariations == source.equipmentVariations)
        #expect([filled.id, filled.name, filled.authorId] == [mine.id, mine.name, mine.authorId])
        #expect(filled.trackableMetrics == mine.trackableMetrics)
        #expect(filler.source(for: filled) == nil)
    }

    @Test func aNameLikeNothingHasNoSource() {
        #expect(filler.source(for: blank("Landmine Twist Thing")) == nil)
    }

    // MARK: - The page

    private final class Interactor: SpyGlobalInteractor, ExerciseGapsInteractor {
        var userExercises: [ExerciseModel] = []
        var systemExercises: [ExerciseModel] = PrebuiltSeedData.exercises
        var error: Error?

        func updateOwnExercises(_ exercises: [ExerciseModel]) async throws {
            if let error { throw error }
            userExercises = userExercises.map { old in exercises.first { $0.id == old.id } ?? old }
        }
    }

    private final class Router: ExerciseGapsRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var edits: [String] = []
        private(set) var alertTitles: [String] = []
        func showEditExerciseView(delegate: EditExerciseDelegate) { edits.append(delegate.exercise.name) }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    @Test func fillingInAllLeavesThoseWithNoMatch() async {
        let interactor = Interactor()
        interactor.userExercises = [blank("Landmine Twist Thing"), blank("DB Row"), PrebuiltSeedData.exercises[0]]
        let router = Router()
        let presenter = ExerciseGapsPresenter(interactor: interactor, router: router)
        #expect(presenter.blanks.map(\.exercise.name) == ["DB Row", "Landmine Twist Thing"])

        interactor.error = TrainingTabTestError.failed
        await presenter.fillAll()
        #expect(presenter.blanks.count == 2)
        #expect(router.alertTitles == [String(localized: "Unable to Save")])

        interactor.error = nil
        await presenter.fillAll()
        #expect(presenter.blanks.map(\.exercise.name) == ["Landmine Twist Thing"])
        presenter.onExercisePressed(presenter.blanks[0].exercise)
        #expect(router.edits == ["Landmine Twist Thing"])
    }
}
