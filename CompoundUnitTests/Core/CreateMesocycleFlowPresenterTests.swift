//
//  CreateMesocycleFlowPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Onboarding goes on only when its handler is called, so the way to know that it was handed on is to
/// call it.
private final class CompletionFlag: @unchecked Sendable {
    private(set) var fired = false

    func fire() { fired = true }
}

/// What a new plan starts from: the workouts done lately, a ready-made plan, one of the user's own, a
/// file, or nothing.
@MainActor
struct CreateMesocycleFlowTests {

    private final class Interactor: SpyGlobalInteractor, CreateMesocycleInteractor {
        var userId: String? = "me"
        var currentUser: UserModel?
        var mesocycles: [Mesocycle] = []
        var prebuiltMesocycles: [Mesocycle] = []
        var workoutSessions: [WorkoutSessionModel] = []
        var allExercises: [ExerciseModel] = []
        var userWorkoutTemplates: [WorkoutTemplateModel] = []
    }

    private final class Router: SpyScreenRouter, CreateMesocycleRouter {
        private(set) var picks: [PlanPickDelegate.Kind] = []
        private(set) var previews: [PrebuiltMesocycleDetailDelegate] = []
        private(set) var designs: [MesocycleDesignDelegate] = []
        private(set) var imports: [ImportProgramDelegate] = []

        func showPlanPickView(delegate: PlanPickDelegate) { picks.append(delegate.kind) }
        func showPrebuiltMesocycleDetailView(delegate: PrebuiltMesocycleDetailDelegate) { previews.append(delegate) }
        func showMesocycleDesignView(delegate: MesocycleDesignDelegate) { designs.append(delegate) }
        func showImportProgramView(delegate: ImportProgramDelegate) { imports.append(delegate) }
        private(set) var workouts: [WorkoutTemplateDetailDelegate] = []
        func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) { workouts.append(delegate) }
        func showWorkoutTrackerView() { record("tracker") }
    }

    private let interactor = Interactor()
    private let router = Router()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func screen(onComplete: (@Sendable () -> Void)? = nil) -> CreateMesocyclePresenter {
        CreateMesocyclePresenter(interactor: interactor, router: router, delegate: CreateMesocycleDelegate(onComplete: onComplete), now: now)
    }

    /// One done `daysAgo`, of a plan's workout.
    private func session(_ name: String, daysAgo: Double, template: String?) -> WorkoutSessionModel {
        let date = now.addingTimeInterval(-daysAgo * 86_400)
        return WorkoutSessionModel(
            id: "\(name)-\(daysAgo)", authorId: "me", name: name, workoutTemplateId: template, mesocycleId: nil,
            dateCreated: date, endedAt: date.addingTimeInterval(2_400), exercises: []
        )
    }

    // MARK: - Never lifted

    /// Three machines, offered until a first workout is done.
    @Test func aFirstDayIsOfferedUntilThereHasBeenOne() throws {
        interactor.allExercises = PrebuiltSeedData.exercises
        let presenter = screen()
        presenter.onFirstDayPressed()
        let workout = try #require(router.workouts.first?.workoutTemplate)
        #expect(workout.exercises.count == 3)
        #expect(workout.exercises.allSatisfy { $0.setTargets.count == 3 && $0.setTargets[0].rirTarget == 3 })
        interactor.workoutSessions = [session("Push", daysAgo: 1, template: nil)]
        #expect(presenter.firstDay == nil)
    }

    @Test func aPhotoOpensTheImporterOnItsCamera() {
        screen().onPhotoPressed()
        #expect(router.imports.map(\.isPhoto) == [true])
    }

    // MARK: - What you've been doing

    @Test func theLastDifferentWorkoutsMakeARoundOldestFirst() throws {
        interactor.mesocycles = [PlanFixtures.plan()]
        interactor.workoutSessions = [
            session("Push", daysAgo: 1, template: "push"), session("Legs", daysAgo: 3, template: "legs"),
            session("Pull", daysAgo: 5, template: "pull"), session("Push", daysAgo: 8, template: "push")
        ]
        let presenter = screen()
        #expect(presenter.recent.map(\.name) == ["Pull", "Legs", "Push"])

        presenter.onRecentPressed()
        let plan = try #require(router.designs.first?.plan)
        #expect(plan.workoutTemplates.map(\.name) == ["Pull", "Legs", "Push"])
        #expect(plan.authorId == "me")
        #expect(plan.name.isEmpty)
        // Copies: changing the new plan mustn't change the workouts it came from.
        #expect(Set(plan.workoutTemplates.map(\.id)).isDisjoint(with: ["push", "pull", "legs"]))
        #expect(!plan.workoutTemplates.flatMap(\.exercises).contains { ["row", "squat", "bench"].contains($0.id) })
    }

    @Test func oneWorkoutOrAnOldOneIsNoRound() {
        interactor.mesocycles = [PlanFixtures.plan()]
        interactor.workoutSessions = [session("Push", daysAgo: 1, template: "push"), session("Legs", daysAgo: 40, template: "legs")]
        let presenter = screen()
        #expect(presenter.recent.isEmpty)
        presenter.onRecentPressed()
        #expect(router.designs.isEmpty)
    }

    /// With no plan to take its targets from and nothing known in it, a workout has nothing to copy.
    @Test func aWorkoutWithNothingToCopyIsLeftOut() {
        interactor.mesocycles = [PlanFixtures.plan()]
        interactor.workoutSessions = [
            session("Push", daysAgo: 1, template: "push"), session("Odd", daysAgo: 2, template: nil), session("Legs", daysAgo: 3, template: "legs")
        ]
        #expect(screen().recent.map(\.name) == ["Legs", "Push"])
    }

    // MARK: - The others

    @Test func oneOfYoursIsCopiedAndKeepsItsName() throws {
        interactor.mesocycles = [PlanFixtures.plan()]
        screen().onYoursPicked(PlanFixtures.plan())
        let plan = try #require(router.designs.first?.plan)
        #expect(plan.id != "plan")
        #expect(plan.name == "Block 2")
        #expect(plan.workoutTemplates.count == 3)
    }

    @Test func nothingIsOneEmptyDay() throws {
        screen().onNothingPressed()
        let plan = try #require(router.designs.first?.plan)
        #expect(plan.workoutTemplates.count == 1)
        #expect(plan.workoutTemplates.first?.exercises.isEmpty == true)
        #expect(plan.name.isEmpty)
    }

    /// There is nobody to author the plan yet.
    @Test func signedOutNothingOpens() {
        interactor.userId = nil
        let presenter = screen()
        presenter.onNothingPressed()
        presenter.onYoursPicked(PlanFixtures.plan())
        #expect(router.designs.isEmpty)
    }

    @Test func onboardingGoesOnFromAnyPlanAndOffersNoFile() {
        let flag = CompletionFlag()
        let presenter = screen(onComplete: { flag.fire() })
        #expect(!presenter.canImport)
        #expect(!presenter.canClose)
        presenter.onNothingPressed()
        router.designs.first?.onComplete?()
        #expect(flag.fired)
    }

    @Test func fromTheLibraryThereIsNothingToGoOnTo() {
        let presenter = screen()
        #expect(presenter.canImport)
        #expect(presenter.canClose)
        presenter.onNothingPressed()
        #expect(router.designs.first?.onComplete == nil)
        presenter.onImportPressed()
        #expect(router.imports.count == 1)
    }

    // MARK: - Choosing a program

    private func program(_ id: String, workouts: Int) -> Mesocycle {
        let days = (0..<7).map { index in
            WorkoutTemplateModel(
                id: "\(id)-day-\(index)",
                authorId: "official",
                name: index < workouts ? "Day \(index)" : "Rest",
                exercises: index < workouts ? [WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)] : []
            )
        }
        return Mesocycle(id: id, authorId: "official", name: id, icon: "flag", colour: "#FF0000", workoutTemplates: days)
    }

    private var shippedPrograms: [Mesocycle] {
        [program("program-push-pull-legs", workouts: 6), program("program-531", workouts: 4),
         program("program-upper-lower", workouts: 4), program("program-full-body", workouts: 3)]
    }

    /// The suggestion follows the onboarding answer to how often the user exercises; 5/3/1 is never
    /// it, and no answer means no suggestion.
    @Test("Test The Recommended Program Follows Exercise Frequency")
    func testTheRecommendedProgramFollowsExerciseFrequency() {
        #expect(CreateMesocyclePresenter.recommendedProgramId(for: .never) == "program-full-body")
        #expect(CreateMesocyclePresenter.recommendedProgramId(for: .oneToTwo) == "program-full-body")
        #expect(CreateMesocyclePresenter.recommendedProgramId(for: .threeToFour) == "program-upper-lower")
        #expect(CreateMesocyclePresenter.recommendedProgramId(for: .fiveToSix) == "program-push-pull-legs")
        #expect(CreateMesocyclePresenter.recommendedProgramId(for: .daily) == "program-push-pull-legs")
        #expect(CreateMesocyclePresenter.recommendedProgramId(for: nil) == nil)
    }

    /// The recommended program is shown on its own, the rest fewest workouts a week first.
    @Test("Test The Recommendation Leads And The Rest Follow By Workouts A Week")
    func testTheRecommendationLeadsAndTheRestFollowByWorkoutsAWeek() {
        let presenter = screen()
        interactor.prebuiltMesocycles = shippedPrograms
        interactor.currentUser = UserModel(userId: "user-1", submittedExerciseFrequency: .threeToFour)

        #expect(presenter.recommendedProgram?.id == "program-upper-lower")
        #expect(presenter.otherPrograms.map(\.id) == ["program-full-body", "program-531", "program-push-pull-legs"])

        interactor.currentUser = UserModel(userId: "user-1")
        #expect(presenter.recommendedProgram == nil)
        #expect(presenter.otherPrograms.count == 4)
    }

    @Test func aReadyMadePlanSaysWhyItIsFirst() {
        interactor.prebuiltMesocycles = shippedPrograms
        interactor.currentUser = UserModel(userId: "user-1", submittedExerciseFrequency: .oneToTwo)
        let presenter = screen()
        #expect(presenter.detail(of: shippedPrograms[3]) == "8 rounds, picked for how often you train")
        #expect(presenter.detail(of: shippedPrograms[0]) == "8 rounds")
    }

    /// Picking a program previews it, and the preview's Start must resume onboarding.
    @Test("Test Picking A Program Previews It With Onboarding's Handler")
    func testPickingAProgramPreviewsItWithOnboardingsHandler() {
        let flag = CompletionFlag()

        screen(onComplete: { flag.fire() }).onProgramPressed(program("program-full-body", workouts: 3))
        router.previews.first?.onStarted?()

        #expect(router.previews.map(\.mesocycle.id) == ["program-full-body"])
        #expect(router.previews.first?.isMakingAPlan == true)
        #expect(flag.fired)
        #expect(interactor.trackedEventNames == ["CreateProgramView_Program_Pressed"])
    }

    @Test("Test Appearing Is Tracked As A Screen View")
    func testAppearingIsTrackedAsAScreenView() {
        screen().onViewAppear()

        #expect(interactor.trackedScreenEventNames == ["CreateProgramView_Appear"])
    }
}
