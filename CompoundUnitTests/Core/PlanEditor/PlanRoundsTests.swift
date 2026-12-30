//
//  PlanRoundsTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// One exercise's sets in each round of a plan.
@MainActor
struct PlanRoundsTests {

    private func screen(_ interactor: SpyPlanInteractor, _ plan: Mesocycle? = nil) -> PlanRoundsPresenter {
        let editor = PlanFixtures.editor(interactor, plan)
        return PlanRoundsPresenter(
            interactor: interactor, router: SpyPlanRouter(), delegate: PlanExerciseDelegate(editor: editor, dayId: "push", slotId: "bench")
        )
    }

    private func counts(_ presenter: PlanRoundsPresenter) -> [Int] {
        (1...presenter.editor.rounds).map { presenter.exercise?.setTargets(forMicrocycle: $0).count ?? 0 }
    }

    @Test func aSetAddedLastsFromThereOn() {
        let presenter = screen(SpyPlanInteractor())
        presenter.onRoundPicked(3)
        presenter.onStepPressed(1)
        #expect(counts(presenter) == [3, 3, 4, 4, 4, 4])
        presenter.onRoundPicked(5)
        presenter.onStepPressed(1)
        // Rounds of their own move by as much, so the shape holds.
        presenter.onRoundPicked(3)
        presenter.onStepPressed(-1)
        #expect(counts(presenter) == [3, 3, 3, 3, 4, 4])
    }

    @Test func aSetForOneRoundLeavesTheNextAlone() {
        let presenter = screen(SpyPlanInteractor())
        presenter.onRoundPicked(2)
        presenter.onScopePicked(.onlyThisRound)
        presenter.onStepPressed(1)
        #expect(counts(presenter) == [3, 4, 3, 3, 3, 3])
        #expect(presenter.reach == "round 2 alone")
    }

    @Test func aRoundKeepsAtLeastOneSet() {
        let presenter = screen(SpyPlanInteractor())
        presenter.onStepPressed(-1)
        presenter.onStepPressed(-1)
        #expect(!presenter.canStep(-1))
        presenter.onStepPressed(-1)
        #expect(counts(presenter) == [1, 1, 1, 1, 1, 1])
    }

    @Test func addingAsYouGoAndBackToTheSame() {
        let presenter = screen(SpyPlanInteractor())
        #expect(presenter.isSameEveryRound)
        presenter.onAddAsYouGoPressed()
        #expect(counts(presenter) == [3, 3, 4, 4, 5, 5])
        #expect(!presenter.isSameEveryRound)
        presenter.onSamePressed()
        #expect(counts(presenter) == [3, 3, 3, 3, 3, 3])
        #expect(presenter.exercise?.setTargetsByMicrocycle.isEmpty == true)
    }

    @Test func roundsDoneStayAsTheyWere() {
        let presenter = screen(PlanFixtures.followed())
        #expect(presenter.picked == 3)
        #expect(presenter.isDone(2))
        presenter.onAddAsYouGoPressed()
        #expect(counts(presenter) == [3, 3, 3, 3, 4, 4])
        presenter.onRoundPicked(1)
        #expect(!presenter.canEdit)
        presenter.onStepPressed(1)
        #expect(counts(presenter) == [3, 3, 3, 3, 4, 4])
    }

    @Test func anEasyRoundGoesByTheOthersAndCanGo() {
        var plan = PlanFixtures.plan(rounds: 5)
        plan.deload = .end
        let presenter = screen(SpyPlanInteractor(), plan)
        presenter.onRoundPicked(5)
        #expect(presenter.sets(5) == MesocycleDeload.setCount(from: 3))
        #expect(!presenter.canEdit)
        presenter.onAddAsYouGoPressed()
        // The easy round is cut from the one before it, not from one set more.
        #expect(counts(presenter) == [3, 3, 4, 4, 4])
        presenter.onNoEasyRoundPressed()
        #expect(presenter.sets(5) == 4)
        #expect(presenter.canEdit)
    }

    @Test func theMuscleIsCountedOverTheWholeRound() {
        let presenter = screen(SpyPlanInteractor())
        // Every exercise of the sample trains the chest: six of three sets.
        #expect(presenter.muscleTitle?.contains("18") == true)
        // A round of three days isn't a week, so there is no week's band to hold it against.
        #expect(presenter.muscleDetail == nil)
        presenter.onStepPressed(1)
        #expect(presenter.muscleTitle?.contains("19") == true)
    }

    /// The rounds' own targets, a rep range for one, outlast a change of sets.
    @Test func aRoundsOwnRepsAreKept() {
        var slot = PlanFixtures.slot("bench")
        slot.setTargetsByMicrocycle = [MicrocycleSetTargets(fromMicrocycle: 3, setTargets: PlanFixtures.targets(3, 5...6))]
        let result = PlanTargets.settingCounts(on: slot, rounds: 4) { _, now in now + 1 }
        #expect(result.setTargets(forMicrocycle: 2).map(\.maxReps) == [12, 12, 12, 12])
        #expect(result.setTargets(forMicrocycle: 4).map(\.maxReps) == [6, 6, 6, 6])
    }
}
