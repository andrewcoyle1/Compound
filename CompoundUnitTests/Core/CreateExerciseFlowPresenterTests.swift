//
//  CreateExerciseFlowPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

private let lifted = EquipmentRef(kind: .freeWeight, id: "dumbbell")
private let bench = EquipmentRef(kind: .supportEquipment, id: "bench")
private let straps = EquipmentRef(kind: .accessoryEquipment, id: "straps")

/// What a new exercise holds before it is made.
@MainActor
struct ExerciseDraftTests {

    @Test func itStartsWithWeightAndReps() {
        let draft = ExerciseDraft()
        #expect(draft.log == .weightReps)
        #expect(draft.metrics == [.weight, .reps])
    }

    @Test func aPickSetsWhatEachSetWritesDown() {
        var draft = ExerciseDraft()
        draft.log = .time
        #expect(draft.metrics == [.duration])
        draft.log = .other
        #expect(draft.log == .other)
        #expect(draft.metrics == [.duration])
        draft.secondMetric = .distanceShort
        #expect(draft.metrics == [.duration, .distanceShort])
        // Taking the first away leaves the second in its place, not a hole.
        draft.firstMetric = nil
        #expect(draft.metrics == [.distanceShort])
        #expect(draft.secondMetric == nil)
        draft.log = .reps
        #expect(draft.log == .reps)
    }

    @Test func theSameMetricTwiceIsOne() {
        var draft = ExerciseDraft()
        draft.log = .other
        draft.firstMetric = .reps
        #expect(draft.metrics == [.reps])
    }

    /// A weight and "just your body" can't both be true.
    @Test func theLastPickedOfAWeightAndTheBodyWins() {
        var draft = ExerciseDraft()
        draft.setBodyweight(true)
        #expect(draft.metrics == [.reps])
        #expect(draft.bodyShare == ExerciseDefinitionRules.bodyweightContributionPreset)
        draft.log = .weightReps
        #expect(!draft.isBodyweight)
        #expect(draft.bodyShare == 0)
    }

    /// An assisted pull-up takes weight away, so it is still the body.
    @Test func assistanceKeepsTheBody() {
        var draft = ExerciseDraft()
        draft.setBodyweight(true)
        draft.log = .other
        draft.secondMetric = .weightPerSideAssistance
        #expect(draft.isBodyweight)
    }

    @Test func whatSteadiesYouIsKeptApartFromWhatYouLift() throws {
        var draft = ExerciseDraft()
        let id = try #require(draft.ways.first?.id)
        draft.setEquipment([bench, lifted, straps], ofWay: id)
        #expect(draft.ways[0].resistanceEquipment == [lifted])
        #expect(draft.ways[0].supportEquipment == [bench, straps])
        #expect(draft.equipment(ofWay: id) == [lifted, bench, straps])
    }

    @Test func theLastWayStays() {
        var draft = ExerciseDraft()
        let first = draft.ways[0].id
        draft.removeWay(first)
        #expect(draft.ways.count == 1)
        draft.ways.append(EquipmentVariation())
        draft.removeWay(first)
        #expect(draft.ways.count == 1)
        #expect(draft.ways[0].id != first)
    }

    @Test func aMuscleTrainsThenHelpsThenNeither() {
        var draft = ExerciseDraft()
        draft.tap(.chest)
        #expect(draft.muscles[.chest] == .primary)
        draft.tap(.chest)
        #expect(draft.muscles[.chest] == .secondary)
        draft.tap(.chest)
        #expect(draft.muscles.isEmpty)
    }

    /// Something that only steadies you is not something to lift, so a bench alone isn't enough.
    @Test func itSaysWhatIsMissing() {
        var draft = ExerciseDraft()
        draft.name = "   "
        #expect(draft.missing == .name)
        draft.name = "Row"
        #expect(draft.missing == .equipment)
        draft.setEquipment([bench], ofWay: draft.ways[0].id)
        #expect(draft.missing == .equipment)
        draft.setEquipment([bench, lifted], ofWay: draft.ways[0].id)
        #expect(draft.missing == nil)
        draft.log = .other
        draft.firstMetric = nil
        draft.firstMetric = nil
        #expect(draft.missing == .metric)
    }

    @Test func everythingReachesTheExercise() {
        var draft = ExerciseDraft()
        draft.name = "  Bench Press "
        draft.setEquipment([lifted, bench], ofWay: draft.ways[0].id)
        draft.ways.append(EquipmentVariation())
        draft.tap(.chest)
        draft.tap(.triceps)
        draft.tap(.triceps)
        draft.type = .compoundUpper
        draft.laterality = .bilateral
        draft.rangeOfMotion = 4
        draft.stability = 2
        draft.bodyShare = 10
        draft.otherNames = "Flat Bench, , Press "
        draft.notes = "Press the bar off the chest."
        let model = draft.model(authorId: "user-42")
        #expect(model.name == "Bench Press")
        #expect(model.authorId == "user-42")
        #expect(!model.isSystemExercise)
        #expect(model.trackableMetrics == [.weight, .reps])
        #expect(model.muscleGroups == [.chest: .primary, .triceps: .secondary])
        #expect(model.type == .compoundUpper)
        #expect(model.laterality == .bilateral)
        #expect(model.rangeOfMotion == 4)
        #expect(model.stability == 2)
        #expect(model.bodyWeightContribution == 10)
        #expect(model.alternateNames == ["Flat Bench", "Press"])
        #expect(model.description == "Press the bar off the chest.")
        // The empty way is dropped: it would count as possible in every gym.
        #expect(model.equipmentVariations.map(\.resistanceEquipment) == [[lifted]])
        #expect(model.equipmentVariations.map(\.supportEquipment) == [[bench]])
    }
}

@MainActor
struct CreateExercisePresenterTests {

    private final class Interactor: SpyGlobalInteractor, CreateExerciseInteractor {
        var currentUser: UserModel?
        var allEquipmentTypes: [AnyEquipment] = GymProfileModel.allEquipmentCatalog
        var saveError: Error?
        var saveDelay: Duration = .zero
        private(set) var saved: [ExerciseModel] = []

        func saveExerciseModel(exercise: ExerciseModel, image: PlatformImage?) async throws {
            try? await Task.sleep(for: saveDelay)
            if let saveError { throw saveError }
            saved.append(exercise)
        }

        private(set) var updated: [ExerciseModel] = []
        func updateOwnExercises(_ exercises: [ExerciseModel]) async throws {
            if let saveError { throw saveError }
            updated += exercises
        }
    }

    private final class Router: CreateExerciseRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var pickers: [EquipmentPickerDelegate] = []
        private(set) var dismissals = 0
        private(set) var dialogTitles: [String] = []

        func showEquipmentPickerView(delegate: EquipmentPickerDelegate) { pickers.append(delegate) }
        func dismissScreen() { dismissals += 1 }
        func showConfirmationDialog(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) {
            dialogTitles.append(title)
        }
    }

    private struct SaveFailure: Error { }

    private struct Screen {
        let presenter: CreateExercisePresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(user: UserModel? = UserModel(userId: "user-1"), isFilled: Bool = false) -> Screen {
        let interactor = Interactor()
        interactor.currentUser = user
        let router = Router()
        let presenter = CreateExercisePresenter(interactor: interactor, router: router)
        if isFilled {
            presenter.draft.name = "Pike Push Up"
            presenter.onBodyweightPressed()
        }
        return Screen(presenter: presenter, interactor: interactor, router: router)
    }

    /// Close on a blank page leaves at once; once anything is typed or picked it asks first.
    @Test func closingAsksOnlyWhenThereIsSomethingToLose() {
        let blank = makeScreen()
        blank.presenter.draft.name = "   "
        blank.presenter.onAddWayPressed()
        blank.presenter.onCancelPressed()
        #expect(blank.router.dialogTitles.isEmpty)
        #expect(blank.router.dismissals == 1)

        let filled = makeScreen()
        filled.presenter.draft.laterality = .unilateral
        filled.presenter.onCancelPressed()
        #expect(filled.router.dialogTitles == ["Discard Changes?"])
        #expect(filled.router.dismissals == 0)
    }

    /// The picker writes into the way it was opened from.
    @Test func thePickerFillsTheWayItWasOpenedFrom() throws {
        let screen = makeScreen()
        screen.presenter.onAddWayPressed()
        let item = try #require(screen.interactor.allEquipmentTypes.first { $0.ref.kind == .freeWeight })
        screen.presenter.onPickEquipmentPressed(screen.presenter.draft.ways[1])
        let picker = try #require(screen.router.pickers.first)
        #expect(picker.items == screen.interactor.allEquipmentTypes)
        picker.chosenItem.wrappedValue = [item.ref]
        #expect(screen.presenter.draft.ways[0].resistanceEquipment.isEmpty)
        #expect(screen.presenter.draft.ways[1].resistanceEquipment == [item.ref])
        #expect(screen.presenter.equipment(of: screen.presenter.draft.ways[1]).map(\.name) == [item.name])
    }

    @Test func theFootCountsTheMuscles() {
        let screen = makeScreen(isFilled: true)
        #expect(screen.presenter.musclesText == "0")
        screen.presenter.onMusclePressed(.chest)
        #expect(screen.presenter.musclesText == "1")
        #expect(screen.presenter.footText == "main muscles")
        screen.presenter.onMusclePressed(.triceps)
        screen.presenter.onMusclePressed(.triceps)
        #expect(screen.presenter.musclesText == "1 + 1")
        #expect(screen.presenter.footText == "main muscles, and helpers")
    }

    @Test func theFootSaysWhatIsMissing() {
        let screen = makeScreen()
        #expect(!screen.presenter.canCreate)
        #expect(screen.presenter.footText == "Give it a name")
        screen.presenter.onCreatePressed()
        #expect(screen.interactor.trackedEventNames.isEmpty)
    }

    @Test func otherNamesStopAtTheirLimit() {
        let screen = makeScreen()
        screen.presenter.onOtherNamesChanged(String(repeating: "a", count: 400))
        #expect(screen.presenter.draft.otherNames.count == ExerciseDraft.otherNamesLimit)
    }

    @Test func bodyShareReadsInTheUsersWeight() {
        let screen = makeScreen(user: UserModel(userId: "user-1", submittedWeightKilograms: 80), isFilled: true)
        #expect(screen.presenter.bodyShareText.contains("60"))
    }

    @Test func creatingSavesItAndLeaves() async {
        let screen = makeScreen(isFilled: true)
        screen.presenter.onCreatePressed()
        #expect(await TestManagers.eventually { screen.router.dismissals == 1 })
        #expect(screen.interactor.saved.map(\.name) == ["Pike Push Up"])
        #expect(screen.interactor.saved.first?.authorId == "user-1")
        #expect(screen.interactor.trackedEventNames == ["CreateExercise_Start", "CreateExercise_Success"])
    }

    @Test func aSecondTapDuringASaveStoresNothingExtra() async {
        let screen = makeScreen(isFilled: true)
        screen.interactor.saveDelay = .milliseconds(100)
        screen.presenter.onCreatePressed()
        #expect(screen.presenter.isSaving)
        screen.presenter.onCreatePressed()
        #expect(await TestManagers.eventually { screen.router.dismissals == 1 })
        #expect(screen.interactor.saved.count == 1)
    }

    @Test func aFailedSaveKeepsThePageAndReportsIt() async {
        let screen = makeScreen(isFilled: true)
        screen.interactor.saveError = SaveFailure()
        screen.presenter.onCreatePressed()
        #expect(await TestManagers.eventually { screen.interactor.trackedEventNames == ["CreateExercise_Start", "CreateExercise_Fail"] })
        #expect(await TestManagers.eventually { !screen.presenter.isSaving })
        #expect(screen.router.dismissals == 0)
        #expect(screen.presenter.draft.name == "Pike Push Up")
    }

    @Test func nobodySignedInStoresNothingAndReportsIt() {
        let screen = makeScreen(user: nil, isFilled: true)
        screen.presenter.onCreatePressed()
        #expect(screen.interactor.saved.isEmpty)
        #expect(screen.interactor.trackedEventNames == ["CreateExercise_Start", "CreateExercise_Fail"])
    }

    // MARK: - Changing one

    private func edit(_ exercise: ExerciseModel, onSave: (@MainActor @Sendable (ExerciseModel) -> Void)? = nil) -> Screen {
        let interactor = Interactor()
        let router = Router()
        let delegate = EditExerciseDelegate(exercise: exercise, onSave: onSave)
        return Screen(presenter: CreateExercisePresenter(interactor: interactor, router: router, editing: delegate), interactor: interactor, router: router)
    }

    /// Opening and saving every built-in exercise's page changes nothing that it doesn't show.
    @Test func theDraftOfAnExerciseIsTheSameExercise() {
        for exercise in PrebuiltSeedData.exercises {
            #expect(ExerciseDraft(exercise).applied(to: exercise) == exercise)
        }
    }

    /// Muscles can be added to a blank one without its equipment, and its id and dates stay.
    @Test func changingOneKeepsWhatIsNotOnThePage() async {
        let blank = ExerciseModel.userMocks[2]
        let screen = edit(blank)
        #expect(!screen.presenter.canCreate)
        #expect(!screen.presenter.hasUnsavedChanges)
        screen.presenter.onMusclePressed(.chest)
        #expect(screen.presenter.canCreate)
        screen.presenter.onCreatePressed()
        #expect(await TestManagers.eventually { screen.router.dismissals == 1 })
        var expected = blank
        expected.muscleGroups = [.chest: .primary]
        #expect(screen.interactor.updated == [expected])
        #expect(screen.interactor.saved.isEmpty)
    }

    /// One an import is making isn't in the library yet, so it goes back to the import.
    @Test func oneNotSavedYetGoesBackToWhoeverOpenedIt() {
        var returned: [ExerciseModel] = []
        let screen = edit(ExerciseModel.userMocks[2]) { returned.append($0) }
        screen.presenter.draft.name = "Crossover"
        screen.presenter.onCreatePressed()
        #expect(returned.map(\.name) == ["Crossover"])
        #expect(screen.router.dismissals == 1)
        #expect(screen.interactor.updated.isEmpty)
    }

    @Test func aFailedChangeKeepsThePage() async {
        let screen = edit(ExerciseModel.userMocks[2])
        screen.interactor.saveError = SaveFailure()
        screen.presenter.onMusclePressed(.chest)
        screen.presenter.onCreatePressed()
        #expect(await TestManagers.eventually { screen.interactor.trackedEventNames == ["EditExercise_Fail"] })
        #expect(screen.router.dismissals == 0)
    }
}
