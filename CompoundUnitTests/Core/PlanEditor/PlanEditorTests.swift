//
//  PlanEditorTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// The copy every screen of the editor writes to: what waits, what is saved, and the ways back.
@MainActor
struct PlanEditorTests {

    @Test func aChangeWaitsOnThisPhoneAndIsNotSaved() {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        editor.edit(exercise: "bench", in: "push") { $0.setTargets = PlanFixtures.targets(4) }
        #expect(editor.changes.count == 1)
        #expect(interactor.saved.isEmpty)
        #expect(interactor.drafts["plan"]?.edited.workoutTemplates[0].exercises[0].setTargets.count == 4)
        editor.dropChanges()
        #expect(editor.changes.isEmpty)
        #expect(interactor.drafts["plan"] == nil)
    }

    @Test func waitingChangesArePickedUpAgain() {
        let interactor = PlanFixtures.followed()
        PlanFixtures.editor(interactor).edit { $0.numMicrocycles = 8 }
        let editor = PlanFixtures.editor(interactor)
        #expect(editor.waitingSince != nil)
        #expect(editor.plan.numMicrocycles == 8)
        editor.keepEditing()
        #expect(editor.waitingSince == nil)
    }

    /// The plan was saved elsewhere in the meantime, with a new name. Neither change loses the other.
    @Test func waitingChangesAreMadeToThePlanAsItNowIs() {
        let interactor = PlanFixtures.followed()
        PlanFixtures.editor(interactor).edit { $0.numMicrocycles = 8 }
        var newer = PlanFixtures.plan()
        newer.name = "Renamed"
        let editor = PlanFixtures.editor(interactor, newer)
        #expect(editor.plan.name == "Renamed")
        #expect(editor.changes.map(\.subject) == [.rounds])
    }

    @Test func savingKeepsTheWayItWasAndCanBeTakenBack() async throws {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        editor.edit { $0.numMicrocycles = 8 }
        try await editor.save()
        #expect(interactor.saved.map(\.numMicrocycles) == [8])
        #expect(editor.changes.isEmpty)
        #expect(editor.lastSave?.changes == 1)
        #expect(interactor.drafts["plan"] == nil)
        #expect(interactor.versions["plan"]?.plan.numMicrocycles == 6)

        try await editor.undoSave()
        #expect(interactor.saved.map(\.numMicrocycles) == [8, 6])
        #expect(editor.plan.numMicrocycles == 6)
        #expect(interactor.versions["plan"] == nil)
    }

    @Test func aFailedSaveLosesNothing() async {
        let interactor = PlanFixtures.followed()
        interactor.saveFails = true
        let editor = PlanFixtures.editor(interactor)
        editor.edit { $0.numMicrocycles = 8 }
        await #expect(throws: SpyPlanInteractor.Failure.self) { try await editor.save() }
        #expect(editor.changes.count == 1)
        #expect(interactor.drafts["plan"] != nil)
        #expect(!editor.isSaving)
    }

    @Test func anEarlierVersionComesBackAsChangesToLookOver() {
        let interactor = PlanFixtures.followed()
        let editor = PlanFixtures.editor(interactor)
        var earlier = PlanFixtures.plan()
        earlier.name = "Before"
        editor.bringBack(PlanVersion(plan: earlier, replacedAt: .now))
        #expect(editor.changes.map(\.subject) == [.name])
        #expect(interactor.saved.isEmpty)
    }

    @Test func aPlanOfRestDaysCannotBeSaved() {
        let interactor = SpyPlanInteractor()
        var plan = PlanFixtures.plan()
        plan.workoutTemplates = [PlanFixtures.day("rest", [])]
        #expect(!PlanFixtures.editor(interactor, plan, isNew: true).canSave)
        #expect(PlanFixtures.editor(interactor).canSave)
    }

    @Test func startingSavesThePlanAndFollowsIt() async throws {
        let interactor = SpyPlanInteractor()
        let editor = PlanFixtures.editor(interactor, isNew: true)
        #expect(editor.changes.isEmpty)
        try await editor.start()
        #expect(interactor.saved.count == 1)
        #expect(interactor.started == ["plan"])
        #expect(!editor.isNew)
        #expect(interactor.versions.isEmpty)
    }

    // MARK: - Rounds

    @Test func roundsDoneCannotBeTakenOff() {
        let editor = PlanFixtures.editor(PlanFixtures.followed())
        #expect(editor.currentRound == 3)
        #expect(editor.workoutsToGo == 12)
        (0..<5).forEach { _ in editor.stepRounds(-1) }
        #expect(editor.rounds == 3)
        #expect(!editor.canStepRounds(-1))
        #expect(editor.workoutsToGo == 3)
        #expect(editor.savedWorkoutsToGo == 12)
    }

    /// Editing the first workout of the next round while the last of this one is still to come.
    @Test func aWorkoutsChangesShowInItsOwnNextRound() {
        let interactor = PlanFixtures.followed()
        let start = interactor.startedAt.addingTimeInterval(7 * 86_400)
        interactor.workoutSessions.append(PlanFixtures.sessions(rounds: 1, of: PlanFixtures.plan(), from: start)[0].renamedId("third"))
        let editor = PlanFixtures.editor(interactor)
        #expect(editor.round(of: "push") == 4)
        #expect(editor.round(of: "pull") == 3)
    }

    /// A day added halfway leaves the rounds already done alone.
    @Test func anAddedDayDoesNotPutTheUserBackInRoundOne() {
        let editor = PlanFixtures.editor(PlanFixtures.followed())
        editor.edit { $0.workoutTemplates.append(PlanFixtures.day("upper", [PlanFixtures.slot("dip")], created: .now)) }
        #expect(editor.currentRound == 3)
        #expect(editor.round(of: "upper") == 3)
        #expect(editor.workoutsToGo == 16)
    }

    @Test func movingADayKeepsWhatWasDone() {
        let editor = PlanFixtures.editor(PlanFixtures.followed())
        editor.edit { $0.workoutTemplates.swapAt(0, 2) }
        #expect(editor.currentRound == 3)
        #expect(editor.changes.map(\.subject) == [.dayOrder])
    }

    // MARK: - The names of days

    @Test func restDaysTakeNoLetterAndTypedNamesStay() {
        let days = [
            WorkoutTemplateModel(id: "1", authorId: "me", name: "Rest", exercises: [PlanFixtures.slot("a")]),
            WorkoutTemplateModel(id: "2", authorId: "me", name: "Rest Day"),
            WorkoutTemplateModel(id: "3", authorId: "me", name: "Leg Day", exercises: [PlanFixtures.slot("b")]),
            WorkoutTemplateModel(id: "4", authorId: "me", name: "Workout A", exercises: [PlanFixtures.slot("c")])
        ]
        #expect(PlanDayNames.renumbered(days).map(\.name) == ["Workout A", "Rest Day", "Leg Day", "Workout C"])
    }

    @Test func aCopiedDayTakesTheNextNameAndIdsOfItsOwn() {
        #expect(PlanNewDay.name(like: "Push Day A", taken: ["Push Day A", "Push Day B"]) == "Push Day C")
        #expect(PlanNewDay.name(like: "Legs", taken: ["Legs", "Legs 2"]) == "Legs 3")
        #expect(PlanNewDay.name(like: "Upper", taken: ["Legs"]) == "Upper")
        var day = PlanFixtures.day("push", [PlanFixtures.slot("bench"), PlanFixtures.slot("press")])
        for index in 0..<2 { day.exercises[index].supersetGroupId = "g" }
        let copy = PlanNewDay.copying(day, authorId: "me", names: ["Push"])
        #expect(copy.name == "Push 2")
        #expect(copy.id != day.id)
        #expect(Set(copy.exercises.map(\.id)).isDisjoint(with: day.exercises.map(\.id)))
        #expect(copy.exercises[0].supersetGroupId != "g")
        #expect(copy.exercises[0].supersetGroupId == copy.exercises[1].supersetGroupId)
    }

    // MARK: - What is kept on this phone

    @Test func eachAccountHasItsOwnAndAVersionLastsThirtyDays() throws {
        let store = PlanEditStore.temporary()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let plan = PlanFixtures.plan(), now = Date()
        try store.keep(PlanDraft(saved: plan, edited: plan, changedAt: now), planId: "plan", userId: "me")
        try store.keep(PlanVersion(plan: plan, replacedAt: now), planId: "plan", userId: "me")
        #expect(store.draft(planId: "plan", userId: "me")?.edited.id == "plan")
        #expect(store.draft(planId: "plan", userId: "other") == nil)
        #expect(store.version(planId: "plan", userId: "me", now: now.addingTimeInterval(29 * 86_400)) != nil)
        #expect(store.version(planId: "plan", userId: "me", now: now.addingTimeInterval(31 * 86_400)) == nil)
        try store.keep(PlanDraft?.none, planId: "plan", userId: "me")
        #expect(store.draft(planId: "plan", userId: "me") == nil)
        store.forget(userId: "me")
        #expect(store.version(planId: "plan", userId: "me", now: now) == nil)
    }
}

private extension WorkoutSessionModel {
    func renamedId(_ id: String) -> WorkoutSessionModel {
        WorkoutSessionModel(
            id: id, authorId: authorId, name: name, workoutTemplateId: workoutTemplateId, mesocycleId: mesocycleId,
            dateCreated: dateCreated, endedAt: endedAt, exercises: []
        )
    }
}
