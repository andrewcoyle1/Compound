//
//  PlanScreensTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

/// What each screen of the plan editor does with a tap.
@MainActor
struct PlanScreensTests {

    private final class Flag: @unchecked Sendable {
        private(set) var isRaised = false
        func raise() { isRaised = true }
    }

    private let router = SpyPlanRouter()

    private func planScreen(_ interactor: SpyPlanInteractor, isNew: Bool = false, onComplete: (@Sendable () -> Void)? = nil) -> PlanPresenter {
        PlanPresenter(interactor: interactor, router: router, plan: PlanFixtures.plan(), isNew: isNew, onComplete: onComplete)
    }

    // MARK: - The plan

    @Test func thePlansMainButtonIsWhatComesNext() async {
        let interactor = PlanFixtures.followed()
        let presenter = planScreen(interactor)
        presenter.onViewAppear()
        #expect(interactor.trackedScreenEventNames == ["ProgramDesignView_Appear"])
        #expect(presenter.main == .done)
        presenter.onRoundsPressed(1)
        #expect(presenter.main == .save)
        await presenter.onMainPressed()
        #expect(interactor.saved.map(\.numMicrocycles) == [7])
        #expect(presenter.main == .done)
        await presenter.onUndoSavePressed()
        #expect(presenter.main == .done)
    }

    @Test func aFailedSaveSaysSo() async {
        let interactor = PlanFixtures.followed()
        interactor.saveFails = true
        let presenter = planScreen(interactor)
        presenter.onRoundsPressed(1)
        await presenter.onMainPressed()
        #expect(presenter.main == .save)
        #expect(interactor.playedHaptics.map { "\($0)" }.last == "error")
    }

    /// Changes left waiting are offered first, and going on from them only puts the card away.
    @Test func waitingChangesComeFirst() async {
        let interactor = PlanFixtures.followed()
        PlanFixtures.editor(interactor).edit { $0.numMicrocycles = 8 }
        let presenter = planScreen(interactor)
        #expect(presenter.main == .keepEditing)
        #expect(presenter.waitingText != nil)
        await presenter.onMainPressed()
        #expect(presenter.main == .save)
        #expect(interactor.saved.isEmpty)
    }

    /// It has a name by then, to keep or change, and starts from there.
    @Test func startingANewPlanInOnboardingGoesOnThere() async throws {
        let interactor = SpyPlanInteractor()
        let flag = Flag()
        let presenter = planScreen(interactor, isNew: true, onComplete: { flag.raise() })
        #expect(presenter.main == .start)
        #expect(!presenter.canSaveWithoutStarting)
        await presenter.onMainPressed()
        #expect(interactor.started.isEmpty)
        let start = try #require(router.names.first?.onStart)
        try await start()
        #expect(interactor.started == ["plan"])
        #expect(flag.isRaised)
    }

    @Test func aNewPlanCanBeSavedWithoutStarting() async {
        let interactor = SpyPlanInteractor()
        let presenter = planScreen(interactor, isNew: true)
        await presenter.onSaveWithoutStartingPressed()
        #expect(interactor.saved.count == 1)
        #expect(interactor.started.isEmpty)
        // It shows as a program of its own, not followed.
        #expect(interactor.macrocycles.map(\.mesocycleIds) == [["plan"]])
        #expect(interactor.currentMacrocycle == nil)
    }

    @Test func aWorkoutTakenOutCanBePutBackAndTheLastOneStays() {
        let presenter = planScreen(PlanFixtures.followed())
        presenter.onTakeOutPressed("pull")
        #expect(presenter.takenOut.map(\.id) == ["pull"])
        presenter.onPutBackPressed(presenter.takenOut[0])
        #expect(presenter.editor.plan.workoutTemplates.map(\.id) == ["push", "pull", "legs"])
        ["push", "pull", "legs"].forEach(presenter.onTakeOutPressed)
        #expect(presenter.editor.plan.workoutTemplates.map(\.id) == ["legs"])
    }

    @Test func movingAWorkout() async {
        let presenter = planScreen(PlanFixtures.followed())
        presenter.onMovePressed(presenter.editor.plan.workoutTemplates[0])
        #expect(presenter.main == .doneMoving)
        presenter.onStepPressed(1)
        presenter.onStepPressed(5)
        #expect(presenter.editor.plan.workoutTemplates.map(\.id) == ["pull", "push", "legs"])
        presenter.onDropped("legs", on: presenter.editor.plan.workoutTemplates[0])
        #expect(presenter.editor.plan.workoutTemplates.map(\.id) == ["legs", "pull", "push"])
        await presenter.onMainPressed()
        #expect(presenter.movingId == nil)
    }

    @Test func deletingAPlan() async {
        let interactor = SpyPlanInteractor()
        await planScreen(interactor).deletePlan()
        #expect(interactor.deleted == ["plan"])
    }

    // MARK: - Its name

    /// Only the name is saved. What else was changed still waits, and no way back brings the old name.
    @Test func aRenameSavesTheNameAloneAndCanBeUndone() async {
        let interactor = PlanFixtures.followed()
        let presenter = planScreen(interactor)
        presenter.onRoundsPressed(1)
        presenter.onRenamePressed()
        #expect(presenter.isNaming)
        await presenter.onRenamed("Heavy")
        #expect(interactor.renamed == ["Heavy"])
        #expect(interactor.saved.isEmpty)
        #expect(presenter.editor.displayName == "Heavy")
        #expect(presenter.editor.changes.count == 1)
        #expect(interactor.drafts["plan"]?.edited.name == "Heavy")
        #expect(presenter.change?.kind == .renamed)

        await presenter.onUndoChangePressed()
        #expect(interactor.renamed == ["Heavy", "Block"])
        #expect(presenter.editor.displayName == "Block")
        #expect(presenter.change == nil)
        #expect(presenter.main == .save)
    }

    @Test func aRenameAfterASaveOutlivesItsUndo() async {
        let interactor = PlanFixtures.followed()
        let presenter = planScreen(interactor)
        presenter.onRoundsPressed(1)
        await presenter.onMainPressed()
        await presenter.onRenamed("Heavy")
        #expect(interactor.versions["plan"]?.plan.name == "Heavy")
        await presenter.onUndoSavePressed()
        #expect(interactor.saved.last?.name == "Heavy")
        #expect(interactor.saved.last?.numMicrocycles == 6)
    }

    @Test func aFailedRenameKeepsTheOldName() async {
        let interactor = PlanFixtures.followed()
        interactor.saveFails = true
        let presenter = planScreen(interactor)
        await presenter.onRenamed("Heavy")
        #expect(presenter.editor.displayName == "Block")
        #expect(presenter.change == nil)
    }

    // MARK: - Its program

    private func inProgram(_ ids: [String], status: Macrocycle.Status, _ interactor: SpyPlanInteractor, asPage: Bool = false) -> PlanPresenter {
        let plan = PlanFixtures.plan()
        interactor.mesocycles = ids.map { id in
            var block = plan
            block.id = id
            return block
        }
        let program = Macrocycle(id: "winter", authorId: "me", name: "Winter", mesocycleIds: ids, status: status, mesocycleStartedAt: interactor.startedAt)
        interactor.macrocycles = [program]
        let onBlockAdded: (@MainActor (ProgramChange) -> Void)? = asPage ? { _ in } : nil
        return PlanPresenter(
            interactor: interactor, router: router, plan: plan, isNew: false,
            program: EditMesocycleDelegate(
                mesocycle: plan, macrocycle: program, place: ids.firstIndex(of: "plan"), onBlockAdded: onBlockAdded
            )
        )
    }

    @Test func itSaysWhereItIsInItsProgram() async {
        let presenter = inProgram(["build", "plan", "peak"], status: .notStarted, SpyPlanInteractor())
        #expect(presenter.subtitle == "Block 2 of 3 in Winter")
        #expect(presenter.main == .done)
        await presenter.onMainPressed()
        #expect(router.environmentDismissals == 1)
    }

    @Test func aProgramOfOneBlockStartsFromItsPage() async {
        let presenter = inProgram(["plan"], status: .notStarted, SpyPlanInteractor(), asPage: true)
        #expect(presenter.subtitle == "1 block, 6 rounds")
        #expect(presenter.main == .start)
        #expect(!presenter.canStartAgain)
        await presenter.onMainPressed()
        #expect(router.starts.map(\.macrocycle.id) == ["winter"])
    }

    @Test func aFollowedProgramOfOneBlockGoesToItsNextWorkout() async {
        let interactor = PlanFixtures.followed()
        let presenter = inProgram(["plan"], status: .active, interactor, asPage: true)
        #expect(presenter.main == .nextWorkout)
        #expect(presenter.canStartAgain)
        await presenter.onMainPressed()
        #expect(router.workoutDetails.first?.workoutTemplate.id == "push")
        #expect(router.workoutDetails.first?.microcycleIndex == 3)
    }

    @Test func aBlockInNoProgramStartsAsOneOfItsOwn() async {
        let interactor = SpyPlanInteractor()
        await planScreen(interactor).onMainPressed()
        #expect(router.starts.map(\.macrocycle.mesocycleIds) == [["plan"]])
        #expect(interactor.macrocycles.isEmpty)
    }

    @Test func aBlockAddedAfterItIsSavedAtOnce() async {
        let interactor = SpyPlanInteractor()
        let presenter = inProgram(["plan"], status: .notStarted, interactor, asPage: true)
        var next = PlanFixtures.plan()
        next.id = "next"
        await presenter.addBlock(next)
        #expect(interactor.macrocycles.first?.mesocycleIds == ["plan", "next"])
    }

    @Test func aBlockMadeForAProgramIsSavedAndHandedOver() async {
        let interactor = SpyPlanInteractor()
        var made: [String] = []
        let presenter = PlanPresenter(interactor: interactor, router: router, plan: PlanFixtures.plan(), isNew: true, onMade: { made.append($0.id) })
        #expect(presenter.main == .addToProgram)
        #expect(!presenter.canSaveWithoutStarting)
        await presenter.onMainPressed()
        #expect(made == ["plan"])
        #expect(interactor.saved.count == 1)
        #expect(interactor.macrocycles.isEmpty)
    }

    // MARK: - A workout

    private func workoutScreen(_ editor: PlanEditor, _ interactor: SpyPlanInteractor) -> PlanWorkoutPresenter {
        PlanWorkoutPresenter(interactor: interactor, router: router, delegate: PlanWorkoutDelegate(editor: editor, dayId: "push"))
    }

    @Test func anExerciseFromThePickerStartsWithThreeSets() throws {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        let presenter = workoutScreen(editor, interactor)
        presenter.onAddPressed()
        let binding = try #require(router.pickers.first).addedExercises
        binding.wrappedValue.append(WorkoutTemplateExercise(exercise: PlanFixtures.exercise("dip"), setRestTimers: false))
        #expect(presenter.exercises.map(\.exercise.id) == ["bench", "press", "dip"])
        #expect(presenter.exercises.map(\.setTargets.count) == [3, 3, 3])
        #expect(presenter.main == .save)
    }

    @Test func pairingTwoExercisesMakesASuperset() async {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        let presenter = workoutScreen(editor, interactor)
        presenter.onPairPressed(presenter.exercises[0])
        #expect(!presenter.isMainEnabled)
        presenter.onExercisePressed(presenter.exercises[1])
        await presenter.onMainPressed()
        #expect(presenter.exercises[0].supersetGroupId != nil)
        #expect(presenter.exercises[0].supersetGroupId == presenter.exercises[1].supersetGroupId)
        presenter.onUnpairPressed(presenter.exercises[0])
        #expect(presenter.exercises.allSatisfy { $0.supersetGroupId == nil })
    }

    // MARK: - An exercise

    private func exerciseScreen(_ editor: PlanEditor, _ interactor: SpyPlanInteractor, _ slotId: String = "bench") -> PlanExercisePresenter {
        PlanExercisePresenter(
            interactor: interactor, router: router, delegate: PlanExerciseDelegate(editor: editor, dayId: "push", slotId: slotId)
        )
    }

    private func sets(_ editor: PlanEditor) -> [Int] {
        (1...6).map { editor.plan.workoutTemplates[0].exercises[0].setTargets(forMicrocycle: $0).count }
    }

    @Test func aChangeLastsFromNowOnUntilOnlyThisRoundIsPicked() {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        let presenter = exerciseScreen(editor, interactor)
        #expect(presenter.offersScope)
        presenter.onSetsPressed(1)
        #expect(sets(editor) == [3, 3, 4, 4, 4, 4])
        presenter.onScopePicked(.onlyThisRound)
        #expect(sets(editor) == [3, 3, 4, 3, 3, 3])
        presenter.onScopePicked(.fromNowOn)
        #expect(sets(editor) == [3, 3, 4, 4, 4, 4])
        presenter.onSetsPressed(-1)
        #expect(editor.changes.isEmpty)
    }

    /// Opened again, it still knows the change was for one round.
    @Test func theScopeIsReadBackFromTheChange() {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        let first = exerciseScreen(editor, interactor)
        first.onSetsPressed(1)
        first.onScopePicked(.onlyThisRound)
        let second = exerciseScreen(editor, interactor)
        #expect(second.scope == .onlyThisRound)
        second.onScopePicked(.fromNowOn)
        #expect(sets(editor) == [3, 3, 4, 4, 4, 4])
    }

    @Test func aPlanNotFollowedHasOneAnswer() {
        let interactor = SpyPlanInteractor()
        let editor = PlanFixtures.editor(interactor)
        let presenter = exerciseScreen(editor, interactor)
        #expect(!presenter.offersScope)
        presenter.onSetsPressed(1)
        presenter.onRepsChanged(5...8)
        presenter.onRepsLeftPressed(1)
        #expect(sets(editor) == [4, 4, 4, 4, 4, 4])
        #expect(presenter.reps == 5...8)
        #expect(presenter.repsLeft == 1)
        #expect(editor.changes.count == 1)
    }

    /// "Each Set, Rest, Notes" is shown the round's own targets, and what comes back goes where they came from.
    @Test func editingEachSetKeepsTheRoundsBefore() throws {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        let presenter = exerciseScreen(editor, interactor)
        presenter.onMorePressed()
        let binding = try #require(router.setTargets.first).exercise
        var edited = binding.wrappedValue
        edited.setTargets = PlanFixtures.targets(5)
        edited.notes = "Slow"
        binding.wrappedValue = edited
        #expect(sets(editor) == [3, 3, 5, 5, 5, 5])
        #expect(presenter.exercise?.notes == "Slow")
    }

    @Test func takingAnExerciseOut() {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        exerciseScreen(editor, interactor).onTakeOutPressed()
        #expect(editor.plan.workoutTemplates[0].exercises.map(\.id) == ["press"])
    }

    // MARK: - Swapping

    @Test func swappingPutsThePickedOneInItsPlace() {
        let interactor = PlanFixtures.followed()
        interactor.allExercises = ["bench", "press", "dip"].map { PlanFixtures.exercise($0) }
        let editor = PlanFixtures.editor(interactor)
        let presenter = PlanSwapPresenter(
            interactor: interactor, router: router, delegate: PlanExerciseDelegate(editor: editor, dayId: "push", slotId: "bench")
        )
        #expect(presenter.picked?.id == "dip")
        presenter.onFound(PlanFixtures.exercise("fly"))
        #expect(presenter.picked?.id == "fly")
        #expect(presenter.effect != nil)
        presenter.onSwapPressed()
        #expect(editor.plan.workoutTemplates[0].exercises.map(\.exercise.id) == ["fly", "press"])
    }

    // MARK: - The changes, how long, and one more day

    @Test func undoingAndSavingFromTheList() async {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        editor.edit {
            $0.numMicrocycles = 8
            $0.name = "Other"
        }
        let presenter = PlanChangesPresenter(interactor: interactor, router: router, delegate: PlanEditorDelegate(editor: editor))
        presenter.onUndoPressed(editor.changes[0])
        #expect(editor.changes.map(\.subject) == [.name])
        await presenter.onSavePressed()
        #expect(interactor.saved.map(\.name) == ["Other"])
        #expect(interactor.saved.map(\.numMicrocycles) == [6])
    }

    @Test func anEasyFirstRoundIsNotOfferedOnceItIsBehind() {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        let presenter = PlanLengthPresenter(interactor: interactor, router: router, delegate: PlanEditorDelegate(editor: editor))
        #expect(presenter.easyRounds == [.end, .none])
        #expect(presenter.limitText != nil)
        presenter.onEasyRoundPicked(.end)
        presenter.onStepPressed(1)
        #expect(editor.changes.map(\.subject) == [.rounds, .easyRound])
    }

    @Test func aNewDayStartsAsACopyOrEmpty() {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        let presenter = PlanAddDayPresenter(interactor: interactor, router: router, delegate: PlanEditorDelegate(editor: editor))
        #expect(presenter.picked == .copy(dayId: "push"))
        #expect(presenter.setsARound == 24)
        presenter.onAddPressed()
        #expect(editor.plan.workoutTemplates.map(\.name) == ["Push", "Pull", "Legs", "Push 2"])
        #expect(editor.currentRound == 3)
        presenter.onPicked(.empty)
        presenter.onAddPressed()
        #expect(editor.plan.workoutTemplates.last?.exercises.isEmpty == true)
    }
}
