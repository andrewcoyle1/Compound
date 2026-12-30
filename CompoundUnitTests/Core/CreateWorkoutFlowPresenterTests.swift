//
//  CreateWorkoutFlowPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Holds a list of template exercises so the presenters' `Binding`-taking APIs can be driven
/// without a view and read back. Main-actor isolated so it is `Sendable`, as `Binding` requires.
@MainActor
private final class CreateWorkoutFlowExerciseBox {
    var value: [WorkoutTemplateExercise]

    init(_ value: [WorkoutTemplateExercise] = []) {
        self.value = value
    }

    var binding: Binding<[WorkoutTemplateExercise]> {
        Binding(
            get: { MainActor.assumeIsolated { self.value } },
            set: { newValue in MainActor.assumeIsolated { self.value = newValue } }
        )
    }
}

/// An exercise targeting whichever muscles the test cares about.
@MainActor
private func flowExercise(
    id: String = UUID().uuidString,
    name: String = "Bench Press",
    muscles: [Muscles: MuscleTargetType] = [.chest: .primary]
) -> ExerciseModel {
    ExerciseModel(
        id: id,
        authorId: "author-1",
        name: name,
        trackableMetrics: [.weight, .reps],
        type: .compoundUpper,
        laterality: .bilateral,
        muscleGroups: muscles,
        isBodyweight: false,
        rangeOfMotion: 4,
        stability: 5,
        bodyWeightContribution: 0,
        alternateNames: []
    )
}

/// A template exercise whose sets are numbered the way the set-target screen numbers them.
@MainActor
private func flowTemplateExercise(
    id: String = UUID().uuidString,
    exercise: ExerciseModel,
    setCount: Int = 1
) -> WorkoutTemplateExercise {
    WorkoutTemplateExercise(
        id: id,
        exercise: exercise,
        setTargets: (1...max(setCount, 1)).prefix(setCount).map { SetTarget(setNumber: $0) },
        setRestTimers: false
    )
}

// MARK: - The page

/// A workout on one page. What the user chose, its name, gym and exercises, all has to reach the
/// saved template.
@MainActor
struct CreateWorkoutPresenterTests {

    private final class Interactor: SpyGlobalInteractor, CreateWorkoutInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var gymProfiles: [GymProfileModel] = []
        var favouriteGymProfile: GymProfileModel?
        var workoutSessions: [WorkoutSessionModel] = []
        var saveError: Error?
        private(set) var saved: [WorkoutTemplateModel] = []

        func saveWorkoutTemplate(workoutTemplate: WorkoutTemplateModel, image: PlatformImage?) async throws {
            await Task.yield()
            if let saveError { throw saveError }
            saved.append(workoutTemplate)
        }
    }

    private final class Router: CreateWorkoutRouter {
        let router = TestRouting.anyRouter
        private(set) var pickers: [ExercisesPickerDelegate] = []
        private(set) var targets: [SetTargetDelegate] = []
        private(set) var newGyms: [CreateGymProfileDelegate] = []
        private(set) var dismissals = 0
        private(set) var dialogs: [String] = []

        func showExercisesPickerView(delegate: ExercisesPickerDelegate) { pickers.append(delegate) }
        func showSetTargetView(delegate: SetTargetDelegate) { targets.append(delegate) }
        func showCreateGymProfileView(delegate: CreateGymProfileDelegate) { newGyms.append(delegate) }
        func dismissScreen() { dismissals += 1 }
        func showConfirmationDialog(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { dialogs.append(title) }
    }

    private struct Screen {
        let presenter: CreateWorkoutPresenter
        let interactor: Interactor
        let router: Router
    }

    private func screen(editing template: WorkoutTemplateModel? = nil, _ change: (Interactor) -> Void = { _ in }) -> Screen {
        let interactor = Interactor()
        change(interactor)
        let router = Router()
        return Screen(
            presenter: CreateWorkoutPresenter(interactor: interactor, router: router, template: template),
            interactor: interactor,
            router: router
        )
    }

    private func gym(_ name: String) -> GymProfileModel { GymProfileModel(id: name, authorId: "user-1", name: name) }

    private var bench: WorkoutTemplateExercise { flowTemplateExercise(id: "bench", exercise: flowExercise(id: "bench"), setCount: 3) }
    private var row: WorkoutTemplateExercise {
        flowTemplateExercise(id: "row", exercise: flowExercise(id: "row", name: "Row", muscles: [.lats: .primary]), setCount: 2)
    }

    private func template(_ exercises: [WorkoutTemplateExercise], gymId: String? = nil) -> WorkoutTemplateModel {
        WorkoutTemplateModel(
            id: "push", authorId: "coach", name: "Push", description: "Heavy", gymProfileId: gymId, imageURL: "https://example.com/a.png",
            dateCreated: Date(timeIntervalSince1970: 1_000), dateModified: Date(timeIntervalSince1970: 1_000), exercises: exercises
        )
    }

    // MARK: Its exercises

    @Test("What the picker adds joins the workout, each with sets to do")
    func adding() throws {
        let screen = screen()
        screen.presenter.onAddPressed()

        let delegate = try #require(screen.router.pickers.first)
        delegate.addedExercises.wrappedValue.append(flowTemplateExercise(id: "new", exercise: flowExercise(id: "new"), setCount: 0))

        #expect(screen.presenter.exercises.map(\.id) == ["new"])
        #expect(screen.presenter.exercises[0].setTargets.count == 3)
        #expect(screen.presenter.canSave)
    }

    @Test("A tap opens an exercise's targets, and what is set there is kept")
    func targets() throws {
        let screen = screen(editing: template([bench, row]))
        screen.presenter.onExercisePressed(row)

        let delegate = try #require(screen.router.targets.first)
        #expect(delegate.exercise.wrappedValue.id == "row")
        delegate.exercise.wrappedValue.setTargets = []

        #expect(screen.presenter.exercises[1].setTargets.isEmpty)
        #expect(screen.presenter.exercises[0].setTargets.count == 3)
    }

    @Test("The arrows move the picked exercise and stop at the ends")
    func moving() {
        let screen = screen(editing: template([bench, row]))
        screen.presenter.onMovePressed(bench)
        screen.presenter.onStepPressed(1)
        #expect(screen.presenter.exercises.map(\.id) == ["row", "bench"])

        screen.presenter.onStepPressed(1)
        #expect(screen.presenter.exercises.map(\.id) == ["row", "bench"])

        screen.presenter.onModeDone()
        screen.presenter.onDropped("bench", on: row)
        #expect(screen.presenter.exercises.map(\.id) == ["bench", "row"])
    }

    @Test("Two exercises become a superset, and taking one out ends it")
    func supersets() {
        let screen = screen(editing: template([bench, row]))
        screen.presenter.onPairPressed(bench)
        screen.presenter.onPairConfirmed()
        #expect(screen.presenter.mode == .pairing(["bench"]))

        screen.presenter.onExercisePressed(row)
        screen.presenter.onPairConfirmed()
        #expect(screen.presenter.mode == .opening)
        #expect(screen.presenter.exercises.allSatisfy { $0.supersetGroupId != nil })
        #expect(screen.presenter.detail(screen.presenter.exercises[0])?.contains("Superset A") == true)

        screen.presenter.onTakeOutPressed(row)
        #expect(screen.presenter.exercises.map(\.id) == ["bench"])
        #expect(screen.presenter.exercises[0].supersetGroupId == nil)
    }

    // MARK: Its gym

    @Test("It opens on its own gym, else the favorite, and never on a deleted one")
    func gyms() {
        var gone = gym("gone")
        gone.deletedAt = .now
        let all = [gone, gym("home"), gym("work")]
        func opened(_ gymId: String?, favorite: GymProfileModel?) -> String? {
            screen(editing: template([bench], gymId: gymId)) {
                $0.gymProfiles = all
                $0.favouriteGymProfile = favorite
            }.presenter.gymId
        }

        #expect(opened("work", favorite: all[1]) == "work")
        #expect(opened("gone", favorite: all[2]) == "work")
        #expect(opened(nil, favorite: gone) == "home")
    }

    @Test("A first gym made from here is used")
    func newGym() throws {
        let screen = screen()
        #expect(screen.presenter.gymId == nil)
        screen.presenter.onNewGymPressed()
        screen.interactor.gymProfiles = [gym("home")]
        try #require(screen.router.newGyms.first).onComplete?()
        #expect(screen.presenter.gymId == "home")
    }

    // MARK: Saving

    @Test("A new one is saved under the user, with the gym and the name typed, and the page closes")
    func savesNew() async throws {
        let screen = screen { $0.gymProfiles = [self.gym("home")] }
        screen.presenter.onAddPressed()
        screen.router.pickers[0].addedExercises.wrappedValue = [bench]
        screen.presenter.name = "  Chest day "
        screen.presenter.onSavePressed()
        // A second tap while it saves is refused.
        #expect(!screen.presenter.canSave)
        screen.presenter.onSavePressed()

        #expect(await TestManagers.eventually { screen.router.dismissals == 1 })
        let saved = try #require(screen.interactor.saved.first)
        #expect(screen.interactor.saved.count == 1)
        #expect(saved.name == "Chest day")
        #expect(saved.authorId == "user-1")
        #expect(saved.gymProfileId == "home")
        #expect(saved.exercises.map(\.id) == ["bench"])
    }

    @Test("Left without a name, it is named after what it trains")
    func suggestedName() async {
        let screen = screen()
        screen.presenter.onAddPressed()
        screen.router.pickers[0].addedExercises.wrappedValue = [bench]
        #expect(screen.presenter.suggestedName == Muscles.chest.name)
        screen.presenter.onSavePressed()
        #expect(await TestManagers.eventually { screen.interactor.saved.first?.name == Muscles.chest.name })
    }

    @Test("An edited one keeps its id, author, picture, description and date")
    func savesEdited() async throws {
        let original = template([bench, row], gymId: "elsewhere")
        let screen = screen(editing: original)
        screen.presenter.name = "Push A"
        screen.presenter.onSavePressed()

        #expect(await TestManagers.eventually { !screen.interactor.saved.isEmpty })
        let saved = screen.interactor.saved[0]
        #expect(saved.id == original.id)
        #expect(saved.name == "Push A")
        #expect(saved.authorId == "coach")
        #expect(saved.description == "Heavy")
        #expect(saved.imageURL == original.imageURL)
        #expect(saved.gymProfileId == "elsewhere")
        #expect(saved.dateCreated == original.dateCreated)
        #expect(saved.dateModified > original.dateModified)
    }

    @Test("Nothing is saved without an exercise or a signed-in user, and a failure keeps the page")
    func refused() async {
        let empty = screen()
        empty.presenter.onSavePressed()
        #expect(!empty.presenter.isSaving)

        let signedOut = screen(editing: template([bench])) { $0.currentUser = nil }
        signedOut.presenter.onSavePressed()
        #expect(!signedOut.presenter.isSaving)

        let failing = screen(editing: template([bench])) { $0.saveError = URLError(.unknown) }
        failing.presenter.onSavePressed()
        #expect(await TestManagers.eventually { !failing.presenter.isSaving })
        #expect(failing.interactor.saved.isEmpty)
        #expect(failing.router.dismissals == 0)
        #expect(failing.presenter.canSave)
    }

    @Test("Closing asks only when something would be lost")
    func closing() {
        let screen = screen(editing: template([bench, row]))
        #expect(!screen.presenter.hasUnsavedChanges)
        screen.presenter.onClosePressed()
        #expect(screen.router.dismissals == 1)

        screen.presenter.onTakeOutPressed(row)
        screen.presenter.onClosePressed()
        #expect(screen.router.dismissals == 1)
        #expect(screen.router.dialogs == ["Discard Changes?"])
    }
}

// MARK: - The exercise picker

/// Ticking exercises to add to the workout being defined. The picker works on a scratch list and
/// only writes into the workout on confirm, so what matters is that backing out leaves the
/// workout alone and confirming adds to it rather than replacing it.
@MainActor
struct WorkoutBuildPickerPresenterTests {

    private final class Interactor: SpyGlobalInteractor, ExercisesPickerInteractor { }

    /// `ExercisesPickerRouter` adds no requirements, and the presenter's only navigation is
    /// `dismissScreen()` — a `GlobalRouter` extension method, statically dispatched, so a double
    /// cannot observe it. The tests assert the committed list instead.
    private final class Router: ExercisesPickerRouter {
        let router: AnyRouter = TestRouting.anyRouter
    }

    private struct Screen {
        let presenter: ExercisesPickerPresenter
        let box: CreateWorkoutFlowExerciseBox
    }

    private func makeScreen(existing: [WorkoutTemplateExercise] = []) -> Screen {
        let box = CreateWorkoutFlowExerciseBox(existing)
        return Screen(
            presenter: ExercisesPickerPresenter(
                interactor: Interactor(),
                router: Router(),
                delegate: ExercisesPickerDelegate(addedExercises: box.binding)
            ),
            box: box
        )
    }

    /// The row is a toggle, so pressing a ticked exercise unticks that one rather than adding a
    /// second copy of it, and leaves the rest of the selection alone.
    @Test("Test Pressing A Selected Exercise Deselects It")
    func testPressingASelectedExerciseDeselectsIt() {
        let screen = makeScreen()
        let squat = flowExercise(id: "squat", name: "Squat")

        screen.presenter.onExercisePressed(exercise: flowExercise(id: "bench", name: "Bench Press"))
        screen.presenter.onExercisePressed(exercise: squat)
        screen.presenter.onExercisePressed(exercise: flowExercise(id: "row", name: "Row"))
        screen.presenter.onExercisePressed(exercise: squat)

        #expect(screen.presenter.workingExercises.map(\.exercise.name) == ["Bench Press", "Row"])
    }

    /// Nothing reaches the workout until the user confirms, so closing the picker after tapping
    /// around must not quietly add exercises.
    @Test("Test Ticking Without Confirming Changes Nothing")
    func testTickingWithoutConfirmingChangesNothing() {
        let screen = makeScreen()

        screen.presenter.onExercisePressed(exercise: flowExercise(name: "Bench Press"))
        screen.presenter.onDismissPressed()

        #expect(screen.box.value.isEmpty)
    }

    @Test("Test Confirming Adds The Selection To The Workout")
    func testConfirmingAddsTheSelectionToTheWorkout() {
        let existing = flowTemplateExercise(exercise: flowExercise(name: "Deadlift"))
        let screen = makeScreen(existing: [existing])

        screen.presenter.onExercisePressed(exercise: flowExercise(id: "bench", name: "Bench Press"))
        screen.presenter.onExercisePressed(exercise: flowExercise(id: "squat", name: "Squat"))
        screen.presenter.onSavePressed()

        #expect(screen.box.value.map(\.exercise.name) == ["Deadlift", "Bench Press", "Squat"])
    }

    /// A newly picked exercise arrives with one set already targeted and numbered from one, so
    /// the workout can be saved without opening the target sheet at all. Rest timers are a
    /// per-exercise override the user has not asked for, so they start off.
    /// The picker starts empty each time it opens, so confirming an exercise the workout already
    /// had appended it a second time.
    @Test("Test Confirming Does Not Add An Exercise The Workout Already Has")
    func testConfirmingDoesNotAddAnExerciseTheWorkoutAlreadyHas() {
        let squat = flowExercise(id: "squat", name: "Squat")
        let screen = makeScreen(existing: [flowTemplateExercise(exercise: squat)])

        screen.presenter.onExercisePressed(exercise: squat)
        screen.presenter.onExercisePressed(exercise: flowExercise(id: "lunge", name: "Lunge"))
        screen.presenter.onSavePressed()

        #expect(screen.box.value.map(\.exercise.name) == ["Squat", "Lunge"])
    }

    @Test("Test A Picked Exercise Starts With One Numbered Set")
    func testAPickedExerciseStartsWithOneNumberedSet() {
        let screen = makeScreen()

        screen.presenter.onExercisePressed(exercise: flowExercise(name: "Bench Press"))
        screen.presenter.onSavePressed()

        #expect(screen.box.value.first?.setTargets.map(\.setNumber) == [1])
        #expect(screen.box.value.first?.setRestTimers == false)
    }
}

// MARK: - The set-target sheet

/// The sheet that sets rep ranges per set for one exercise. Its editing is pinned in
/// `WorkoutBuildUnsavedChangesTests`; this pins the analytics.
@MainActor
struct WorkoutBuildSetTargetPresenterTests {

    private final class Interactor: SpyGlobalInteractor, SetTargetInteractor {
        var workoutSettings = WorkoutSettings(authorId: "user-1")
        var allExercises: [ExerciseModel] = []
    }

    /// `onDismissPressed()` goes through `dismissScreen()`, a `GlobalRouter` extension method that
    /// dispatches statically and never reaches this double. There is nothing to record.
    private final class Router: SetTargetRouter {
        let router: AnyRouter = TestRouting.anyRouter
        func showSetPlanDetailView(delegate: SetPlanDetailDelegate) { }
        func showExercisesPickerView(delegate: ExercisesPickerDelegate) { }
        func showWeeklyTargetsView(delegate: WeeklyTargetsDelegate) { }
    }

    private func makeScreen() -> (SetTargetPresenter, Interactor) {
        let interactor = Interactor()
        let box = CreateWorkoutFlowExerciseBox([flowTemplateExercise(exercise: flowExercise())])
        let exercise = Binding(
            get: { MainActor.assumeIsolated { box.value[0] } },
            set: { newValue in MainActor.assumeIsolated { box.value[0] = newValue } }
        )
        return (SetTargetPresenter(interactor: interactor, router: Router(), delegate: SetTargetDelegate(exercise: exercise)), interactor)
    }

    @Test("Test Appearing And Leaving Are Tracked Separately")
    func testAppearingAndLeavingAreTrackedSeparately() {
        let (presenter, interactor) = makeScreen()

        presenter.onViewAppear()
        presenter.onViewDisappear()

        #expect(interactor.trackedScreenEventNames == ["SetTargetView_Appear"])
        #expect(interactor.trackedEventNames == ["SetTargetView_Disappear"])
    }
}
