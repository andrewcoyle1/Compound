//
//  TrainingLibraryPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//
//  The rest of the Training tab's read-mostly screens. Split from `TrainingHomePresenterTests`
//  only because one file for all eight suites runs past the 750-line lint limit; the shared
//  fixtures live there.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

// MARK: - Exercise settings

/// The per-exercise settings sheet: which units this exercise is logged in, how long its rest is,
/// and the note carried into every session of it.
///
/// Each setting has a subtitle that has to say what is actually stored — "Default (1:30)" when there
/// is no override and a formatted custom time when there is — and clearing an override has to mean
/// removing it rather than storing zero seconds.
@MainActor
struct TrainingExerciseSettingsPresenterTests {

    private final class Interactor: SpyGlobalInteractor, ExerciseSettingsInteractor {
        var workoutSettings = WorkoutSettings(authorId: "author-1")
        var preference = ExerciseUnitPreference(exerciseModelId: "bench")
        var note: String?
        var restOverride: Int?
        private(set) var savedNotes: [String?] = []
        private(set) var savedRestOverrides: [Int?] = []
        private(set) var savedWeightUnits: [ExerciseWeightUnit] = []
        private(set) var savedDistanceUnits: [ExerciseDistanceUnit] = []

        func getPreference(templateId: String) -> ExerciseUnitPreference { preference }

        func setWeightUnit(_ unit: ExerciseWeightUnit, for templateId: String) { savedWeightUnits.append(unit) }

        func setDistanceUnit(_ unit: ExerciseDistanceUnit, for templateId: String) { savedDistanceUnits.append(unit) }

        func exerciseNote(for exerciseId: String) -> String? { note }

        func setExerciseNote(_ note: String?, for exerciseId: String) async throws { savedNotes.append(note) }

        func exerciseRestOverride(for exerciseId: String) -> Int? { restOverride }

        func setExerciseRestOverride(_ seconds: Int?, for exerciseId: String) async throws {
            savedRestOverrides.append(seconds)
        }
    }

    private final class Router: ExerciseSettingsRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var noteDelegates: [WorkoutNotesDelegate] = []
        private(set) var restPrimaryActions: [() -> Void] = []
        private(set) var restMinutes: [Binding<Int>] = []
        private(set) var restSeconds: [Binding<Int>] = []

        func showExerciseModelDetailView(delegate: ExerciseModelDetailDelegate) { shown.append("exerciseDetail") }

        func showWorkoutNotesView(delegate: WorkoutNotesDelegate) {
            shown.append("notes")
            noteDelegates.append(delegate)
        }

        func showRestTimerSettingsView(delegate: RestTimerSettingsDelegate) {
            shown.append("restTimerSettings")
        }

        func showRestModal(
            primaryButtonAction: @escaping () -> Void,
            secondaryButtonAction: @escaping () -> Void,
            minutesSelection: Binding<Int>,
            secondsSelection: Binding<Int>
        ) {
            shown.append("rest")
            restPrimaryActions.append(primaryButtonAction)
            restMinutes.append(minutesSelection)
            restSeconds.append(secondsSelection)
        }
    }

    private struct Screen {
        let presenter: ExerciseSettingsPresenter
        let interactor: Interactor
        let router: Router
        let exercise: ExerciseModel
    }

    private func makeScreen(
        preference: ExerciseUnitPreference? = nil,
        note: String? = nil,
        restOverride: Int? = nil
    ) -> Screen {
        let exercise = TrainingTabFixture.exercise("Bench")
        let interactor = Interactor()
        if let preference { interactor.preference = preference }
        interactor.note = note
        interactor.restOverride = restOverride
        let router = Router()
        return Screen(
            presenter: ExerciseSettingsPresenter(interactor: interactor, router: router, exercise: exercise),
            interactor: interactor,
            router: router,
            exercise: exercise
        )
    }

    // MARK: - Subtitles

    /// With no override the row has to show the global default, so the user can see what they are
    /// about to change before they change it.
    @Test("Test Rest Shows The Global Default When Nothing Is Overridden")
    func testRestShowsTheGlobalDefaultWhenNothingIsOverridden() {
        let screen = makeScreen()
        screen.interactor.workoutSettings.defaultRestDurationSeconds = 120

        #expect(screen.presenter.restSubtitle == "Default (2:00)")
    }

    @Test("Test A Custom Rest Reads As Minutes And Seconds")
    func testACustomRestReadsAsMinutesAndSeconds() {
        #expect(makeScreen(restOverride: 150).presenter.restSubtitle == "Custom (2:30)")
    }

    /// Seconds are padded, so sixty-five seconds reads "1:05" rather than "1:5".
    @Test("Test Single Digit Seconds Are Padded")
    func testSingleDigitSecondsArePadded() {
        #expect(makeScreen(restOverride: 65).presenter.restSubtitle == "Custom (1:05)")
    }

    @Test("Test An Empty Note Reads As None")
    func testAnEmptyNoteReadsAsNone() {
        #expect(makeScreen(note: "   ").presenter.noteSubtitle == "None")
    }

    /// The row is one line, so a multi-line note is previewed by its first line rather than
    /// collapsing into a run-on.
    @Test("Test A Multi Line Note Is Previewed By Its First Line")
    func testAMultiLineNoteIsPreviewedByItsFirstLine() {
        #expect(makeScreen(note: "Elbows tucked\nPause at chest").presenter.noteSubtitle == "Elbows tucked")
    }

    // MARK: - Units

    @Test("Test Choosing A Weight Unit Saves It And Keeps The Distance Unit")
    func testChoosingAWeightUnitSavesItAndKeepsTheDistanceUnit() {
        let screen = makeScreen(
            preference: ExerciseUnitPreference(exerciseModelId: "bench", weightUnit: .kilograms, distanceUnit: .miles)
        )

        screen.presenter.onSelectWeightUnit(.pounds)

        #expect(screen.interactor.savedWeightUnits == [.pounds])
        #expect(screen.presenter.unitPreference.weightUnit == .pounds)
        #expect(screen.presenter.unitPreference.distanceUnit == .miles)
    }

    @Test("Test Choosing A Distance Unit Saves It And Keeps The Weight Unit")
    func testChoosingADistanceUnitSavesItAndKeepsTheWeightUnit() {
        let screen = makeScreen(
            preference: ExerciseUnitPreference(exerciseModelId: "bench", weightUnit: .pounds, distanceUnit: .meters)
        )

        screen.presenter.onSelectDistanceUnit(.miles)

        #expect(screen.interactor.savedDistanceUnits == [.miles])
        #expect(screen.presenter.unitPreference.weightUnit == .pounds)
        #expect(screen.presenter.unitPreference.distanceUnit == .miles)
    }

    // MARK: - Rest

    /// The picker opens on the time already set, so editing an override is an adjustment rather
    /// than re-entering it from zero.
    @Test("Test The Rest Picker Opens On The Time Already Set")
    func testTheRestPickerOpensOnTheTimeAlreadySet() {
        let screen = makeScreen(restOverride: 150)

        screen.presenter.onRestTimerPressed()

        #expect(screen.presenter.restPickerMinutes == 2)
        #expect(screen.presenter.restPickerSeconds == 30)
    }

    @Test("Test The Rest Picker Opens At Zero When Nothing Is Overridden")
    func testTheRestPickerOpensAtZeroWhenNothingIsOverridden() {
        let screen = makeScreen()
        screen.presenter.restPickerMinutes = 4

        screen.presenter.onRestTimerPressed()

        #expect(screen.presenter.restPickerMinutes == 0)
        #expect(screen.presenter.restPickerSeconds == 0)
    }

    @Test("Test Confirming The Picker Saves The Chosen Rest")
    func testConfirmingThePickerSavesTheChosenRest() async {
        let screen = makeScreen()
        screen.presenter.onRestTimerPressed()

        screen.router.restMinutes.first.map { $0.wrappedValue = 1 }
        screen.router.restSeconds.first.map { $0.wrappedValue = 45 }
        screen.router.restPrimaryActions.first?()
        await TestManagers.eventually { !screen.interactor.savedRestOverrides.isEmpty }

        #expect(screen.interactor.savedRestOverrides == [105])
        #expect(screen.presenter.restSubtitle == "Custom (1:45)")
    }

    /// Winding the picker back to zero means "use the default again", so the override is removed
    /// rather than stored as a rest of no seconds.
    @Test("Test Winding The Picker To Zero Clears The Override")
    func testWindingThePickerToZeroClearsTheOverride() async {
        let screen = makeScreen(restOverride: 150)
        screen.interactor.workoutSettings.defaultRestDurationSeconds = 90
        screen.presenter.onRestTimerPressed()

        screen.router.restMinutes.first.map { $0.wrappedValue = 0 }
        screen.router.restSeconds.first.map { $0.wrappedValue = 0 }
        screen.router.restPrimaryActions.first?()
        await TestManagers.eventually { !screen.interactor.savedRestOverrides.isEmpty }

        #expect(screen.interactor.savedRestOverrides == [Int?.none])
        #expect(screen.presenter.restSubtitle == "Default (1:30)")
    }

    // MARK: - Note

    @Test("Test Saving A Note Stores It Trimmed")
    func testSavingANoteStoresItTrimmed() async {
        let screen = makeScreen()
        screen.presenter.onNotePressed()

        screen.router.noteDelegates.first.map { $0.notes.wrappedValue = "  Elbows tucked  " }
        screen.router.noteDelegates.first?.onSave()
        await TestManagers.eventually { !screen.interactor.savedNotes.isEmpty }

        #expect(screen.interactor.savedNotes == ["Elbows tucked"])
    }

    /// Emptying the note removes it rather than storing a blank string, so the row goes back to
    /// reading "None".
    @Test("Test Emptying A Note Removes It")
    func testEmptyingANoteRemovesIt() async {
        let screen = makeScreen(note: "Elbows tucked")
        screen.presenter.onNotePressed()

        screen.router.noteDelegates.first.map { $0.notes.wrappedValue = "   " }
        screen.router.noteDelegates.first?.onSave()
        await TestManagers.eventually { !screen.interactor.savedNotes.isEmpty }

        #expect(screen.interactor.savedNotes == [String?.none])
        #expect(screen.presenter.noteSubtitle == "None")
    }

    @Test("Test Info Opens The Exercise Detail")
    func testInfoOpensTheExerciseDetail() {
        let screen = makeScreen()

        screen.presenter.onInfoPressed()

        #expect(screen.router.shown == ["exerciseDetail"])
    }

    @Test("Test Appearing And Leaving Are Both Tracked")
    func testAppearingAndLeavingAreBothTracked() {
        let screen = makeScreen()
        let delegate = ExerciseSettingsDelegate(exercise: screen.exercise)

        screen.presenter.onViewAppear(delegate: delegate)
        screen.presenter.onViewDisappear(delegate: delegate)

        #expect(screen.interactor.trackedScreenEventNames == ["ExerciseSettingsView_Appear"])
        #expect(screen.interactor.trackedEventNames == ["ExerciseSettingsView_Disappear"])
    }
}

// MARK: - Workout history

/// Every workout the user has finished, newest first.
///
/// The list is headed "Completed Workouts" and counted in that header, so what it holds has to be
/// finished work: not the session running right now, and not the rest days the active mesocycle
/// pre-creates for dates that have not arrived.
@MainActor
struct TrainingWorkoutHistoryPresenterTests {

    private final class Interactor: SpyGlobalInteractor, WorkoutHistoryInteractor {
        var currentUser: UserModel?
        var workoutSessions: [WorkoutSessionModel] = []
        var stravaImportedActivities: [StravaImportedActivity] = []
        private(set) var saved: [WorkoutSessionModel] = []
        private(set) var syncCount = 0

        func saveWorkoutSession(_ session: WorkoutSessionModel) async throws { saved.append(session) }

        func syncAllRemoteDataIfLoggedIn() async { syncCount += 1 }
    }

    private final class Router: WorkoutHistoryRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var sessionDetailDelegates: [WorkoutSessionDetailDelegate] = []

        func showDevSettingsView() { shown.append("devSettings") }

        func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate) {
            shown.append("sessionDetail")
            sessionDetailDelegates.append(delegate)
        }
    }

    private struct Screen {
        let presenter: WorkoutHistoryPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(sessions: [WorkoutSessionModel] = []) -> Screen {
        let interactor = Interactor()
        interactor.workoutSessions = sessions
        let router = Router()
        return Screen(
            presenter: WorkoutHistoryPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    @Test("Test The Most Recent Workout Is First")
    func testTheMostRecentWorkoutIsFirst() {
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "older", on: TrainingTabFixture.date(day: 9)),
            TrainingTabFixture.session(id: "newest", on: TrainingTabFixture.date(day: 13)),
            TrainingTabFixture.session(id: "middle", on: TrainingTabFixture.date(day: 11))
        ])

        #expect(screen.presenter.workoutSessions.map(\.id) == ["newest", "middle", "older"])
    }

    /// The workout being logged right now is saved the moment it starts, so it sits in the same
    /// collection as finished ones. It is not history yet — and its row would draw with no date
    /// and no duration.
    @Test("Test The Workout Still Running Is Not In The History")
    func testTheWorkoutStillRunningIsNotInTheHistory() {
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "done", on: TrainingTabFixture.date(day: 11)),
            TrainingTabFixture.session(id: "live", on: TrainingTabFixture.date(day: 13), finished: false)
        ])

        #expect(screen.presenter.workoutSessions.map(\.id) == ["done"])
    }

    /// Rest days are sessions only so the mesocycle can count them done, including the ones it
    /// writes ahead for days still to come. None of them is a workout.
    @Test("Test Rest Days Are Not In The History")
    func testRestDaysAreNotInTheHistory() {
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "done", on: TrainingTabFixture.date(day: 11)),
            TrainingTabFixture.session(id: "past-rest", name: "Rest", on: TrainingTabFixture.date(day: 12), isRestDay: true),
            TrainingTabFixture.session(
                id: "future-rest",
                name: "Rest",
                on: Date().addingTimeInterval(86_400),
                isRestDay: true
            )
        ])

        #expect(screen.presenter.workoutSessions.map(\.id) == ["done"])
    }

    @Test("Test Deleted Workouts Are Not In The History")
    func testDeletedWorkoutsAreNotInTheHistory() {
        var deleted = TrainingTabFixture.session(id: "deleted", on: TrainingTabFixture.date(day: 12))
        deleted.deletedAt = TrainingTabFixture.date(day: 13)
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "done", on: TrainingTabFixture.date(day: 11)),
            deleted
        ])

        #expect(screen.presenter.workoutSessions.map(\.id) == ["done"])
    }

    @Test("Test Pressing A Workout Opens It")
    func testPressingAWorkoutOpensIt() {
        let screen = makeScreen()
        let session = TrainingTabFixture.session(id: "s1", name: "Push", on: TrainingTabFixture.date(day: 11))

        screen.presenter.onWorkoutSessionPressed(session: session, layoutMode: .tabBar)

        #expect(screen.router.sessionDetailDelegates.first?.initialSession.id == "s1")
        // History is pushed now, so the session pushes onto the same stack instead of a sheet.
        #expect(screen.router.sessionDetailDelegates.first?.isWorkoutSummary == false)
        #expect(screen.presenter.selectedSession?.id == "s1")
    }

    @Test("Test A Missed Workout Is Saved On Its Day And Opens")
    func testAMissedWorkoutIsSavedOnItsDayAndOpens() async {
        let last = TrainingTabFixture.session(id: "s1", name: "Push", on: TrainingTabFixture.date(day: 11))
        let screen = makeScreen(sessions: [last])
        let day = TrainingTabFixture.date(day: 9)

        await screen.presenter.onMissedPicked(last, at: day, isFilled: true)

        #expect(screen.interactor.saved.map(\.name) == ["Push"])
        #expect(screen.interactor.saved.first?.dateCreated == day)
        #expect(screen.interactor.saved.first?.id != "s1")
        #expect(screen.router.sessionDetailDelegates.count == 1)
    }

    @Test("Test The List Holds The Month Shown Until Something Is Searched")
    func testTheListHoldsTheMonthShownUntilSomethingIsSearched() {
        let screen = makeScreen(sessions: [TrainingTabFixture.session(id: "old", name: "Push", on: TrainingTabFixture.date(day: 9))])
        #expect(screen.presenter.listed.isEmpty == !screen.presenter.calendar.isDate(
            TrainingTabFixture.date(day: 9), equalTo: screen.presenter.now, toGranularity: .month
        ))

        screen.presenter.searchText = "pus"

        #expect(screen.presenter.listed.map(\.id) == ["old"])
    }

    /// Reload is the empty state's retry. Sessions arrive through a live listener, so it re-runs
    /// the remote sync and reports both ends of it.
    @Test("Test Reload Re-Runs The Remote Sync")
    func testReloadReRunsTheRemoteSync() async {
        let screen = makeScreen()

        screen.presenter.onReloadPressed()
        await TestManagers.eventually { !screen.presenter.isLoading }

        #expect(screen.interactor.syncCount == 1)
        #expect(screen.interactor.trackedEventNames == [
            "WorkoutHistoryView_SyncSessions_Start",
            "WorkoutHistoryView_SyncSessions_Success"
        ])
    }

    /// Tapping reload twice is one sync, not two — otherwise an impatient user fans out a request
    /// per tap.
    @Test("Test Reloading Twice Only Syncs Once")
    func testReloadingTwiceOnlySyncsOnce() async {
        let screen = makeScreen()

        screen.presenter.onReloadPressed()
        screen.presenter.onReloadPressed()
        await TestManagers.eventually { !screen.presenter.isLoading }

        #expect(screen.interactor.syncCount == 1)
    }

    @Test("Test Appearing And Leaving Are Both Tracked")
    func testAppearingAndLeavingAreBothTracked() {
        let screen = makeScreen()

        screen.presenter.onViewAppear()
        screen.presenter.onViewDisappear()

        #expect(screen.interactor.trackedScreenEventNames == ["WorkoutHistoryView_Appear"])
        #expect(screen.interactor.trackedEventNames == ["WorkoutHistoryView_Disappear"])
    }
}

// MARK: - Mesocycle library

/// The training mesocycle library: the one mesocycle in use, and the ones saved for later.
///
/// The saved list has to exclude whichever mesocycle is active, or the active mesocycle appears twice —
/// once at the top of the screen and once among the alternatives.
@MainActor
struct MesocycleManagementPresenterTests {

    private final class Interactor: SpyGlobalInteractor, MesocycleLibraryInteractor {
        var activeMesocycle: Mesocycle?
        var mesocycles: [Mesocycle] = []
        var prebuiltMesocycles: [Mesocycle] = []
        var deleteError: Error?
        private(set) var activatedMesocycleIds: [String] = []
        private(set) var deletedMesocycleIds: [String] = []

        func setActiveMesocycle(mesocycleId: String) async throws { activatedMesocycleIds.append(mesocycleId) }

        func deleteMesocycle(mesocycleId: String) async throws {
            if let deleteError { throw deleteError }
            deletedMesocycleIds.append(mesocycleId)
        }
    }

    private final class Router: MesocycleLibraryRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var editDelegates: [EditMesocycleDelegate] = []

        /// Bound on the class declaring the conformance, or the protocol's default implementation
        /// runs and the alert escapes to the real router unseen.
        private(set) var alertTitles: [String] = []

        func showAlert(error: Error) { alertTitles.append("Error") }
        private(set) var alertSubtitles: [String?] = []

        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) {
            alertTitles.append(title)
            alertSubtitles.append(subtitle)
        }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }

        func showDevSettingsView() { shown.append("devSettings") }
        func showCreateMesocycleView(delegate: CreateMesocycleDelegate) { shown.append("createProgram") }
        func showPrebuiltMesocycleDetailView(mesocycle: Mesocycle) { shown.append("prebuilt:\(mesocycle.id)") }
        func showImportProgramView() { shown.append("importProgram") }

        func showEditMesocycleView(delegate: EditMesocycleDelegate) {
            shown.append("editProgram")
            editDelegates.append(delegate)
        }
    }

    private struct Screen {
        let presenter: MesocycleLibraryPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(mesocycles: [Mesocycle] = [], active: Mesocycle? = nil) -> Screen {
        let interactor = Interactor()
        interactor.mesocycles = mesocycles
        interactor.activeMesocycle = active
        let router = Router()
        return Screen(
            presenter: MesocycleLibraryPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    @Test("Test The Active Program Is Left Out Of The Saved List")
    func testTheActiveMesocycleIsLeftOutOfTheSavedList() {
        let push = TrainingTabFixture.mesocycle("Push Pull Legs", id: "ppl")
        let upper = TrainingTabFixture.mesocycle("Upper Lower", id: "ul")
        let screen = makeScreen(mesocycles: [push, upper], active: push)

        #expect(screen.presenter.nonActiveMesocycles.map(\.id) == ["ul"])
        #expect(screen.presenter.savedMesocycles.count == 2)
    }

    @Test("Test With No Program In Use Every Saved Program Is Offered")
    func testWithNoMesocycleInUseEverySavedMesocycleIsOffered() {
        let screen = makeScreen(mesocycles: [
            TrainingTabFixture.mesocycle("Push Pull Legs", id: "ppl"),
            TrainingTabFixture.mesocycle("Upper Lower", id: "ul")
        ])

        #expect(screen.presenter.nonActiveMesocycles.map(\.id) == ["ppl", "ul"])
    }

    /// The `onAppear`/`onDisappear` cases were declared with the screen but it had no hooks to
    /// send them, so this was the one screen absent from screen views entirely.
    @Test("Test The Screen Reports Itself As A Screen View")
    func testTheScreenReportsItselfAsAScreenView() {
        let screen = makeScreen()

        screen.presenter.onViewAppear()
        screen.presenter.onViewDisappear()

        #expect(screen.interactor.trackedScreenEventNames == ["TrainingProgramLibraryView_Appear"])
        #expect(screen.interactor.trackedEventNames == ["TrainingProgramLibraryView_Disappear"])
    }

    @Test("Test Deleting A Program Removes It And Is Reported")
    func testDeletingAMesocycleRemovesItAndIsReported() async {
        let screen = makeScreen()

        await screen.presenter.deleteMesocycle(TrainingTabFixture.mesocycle("Upper Lower", id: "ul"))

        #expect(screen.interactor.deletedMesocycleIds == ["ul"])
        #expect(screen.interactor.trackedEventNames == [
            "TrainingProgramLibraryView_DeleteProgram_Start",
            "TrainingProgramLibraryView_DeleteProgram_Success"
        ])
    }

    /// A delete that fails is logged as a failure rather than a success, so a mesocycle that is still
    /// there is not reported as gone.
    @Test("Test A Failed Delete Is Reported As A Failure")
    func testAFailedDeleteIsReportedAsAFailure() async {
        let screen = makeScreen()
        screen.interactor.deleteError = TrainingTabTestError.failed

        await screen.presenter.deleteMesocycle(TrainingTabFixture.mesocycle("Upper Lower", id: "ul"))

        #expect(screen.interactor.deletedMesocycleIds.isEmpty)
        #expect(screen.interactor.trackedEventNames == [
            "TrainingProgramLibraryView_DeleteProgram_Start",
            "TrainingProgramLibraryView_DeleteProgram_Fail"
        ])
        // And reported to the user: the mesocycle is still in the list, so the confirmed delete
        // otherwise reads as having done nothing.
        #expect(screen.router.alertTitles == ["Unable to Delete Mesocycle"])
    }

    /// Swiping a saved mesocycle asks first, and the question does not talk about scheduled workouts
    /// that only the active mesocycle has.
    @Test("Test Deleting A Saved Program Asks With Saved Program Copy")
    func testDeletingASavedMesocycleAsksWithSavedMesocycleCopy() {
        let push = TrainingTabFixture.mesocycle("Push Pull Legs", id: "ppl")
        let upper = TrainingTabFixture.mesocycle("Upper Lower", id: "ul")
        let screen = makeScreen(mesocycles: [push, upper], active: push)

        screen.presenter.showDeleteAlert(mesocycle: upper)
        screen.presenter.showDeleteAlert(mesocycle: push)

        #expect(screen.router.alertTitles == ["Delete Mesocycle", "Delete Mesocycle"])
        #expect(screen.router.alertSubtitles.first == "Delete 'Upper Lower'? This can't be undone.")
        #expect(screen.router.alertSubtitles.last??.contains("active mesocycle") == true)
        #expect(screen.interactor.deletedMesocycleIds.isEmpty)
    }

    @Test("Test Pressing A Saved Program Opens That Program For Editing")
    func testPressingASavedMesocycleOpensThatMesocycleForEditing() {
        let screen = makeScreen()

        screen.presenter.onSavedMesocyclePressed(TrainingTabFixture.mesocycle("Upper Lower", id: "ul"))

        #expect(screen.router.editDelegates.first?.mesocycle.id == "ul")
    }

    @Test("Test Creating A Program Opens The Builder")
    func testCreatingAMesocycleOpensTheBuilder() {
        let screen = makeScreen()

        screen.presenter.onCreateMesocyclePressed()

        #expect(screen.router.shown == ["createProgram"])
    }

    @Test("Test Importing A Program Opens The Import Screen")
    func testImportingAProgramOpensTheImportScreen() {
        let screen = makeScreen()

        screen.presenter.onImportProgramPressed()

        #expect(screen.router.shown == ["importProgram"])
    }
}

// MARK: - Workout library and the mesocycle rows

/// The workout library list, which is only a door: pressing a workout opens its detail, and the
/// detail is handed a callback that opens the tracker once the workout is actually started.
@MainActor
struct TrainingWorkoutsLibraryPresenterTests {

    private final class Interactor: SpyGlobalInteractor, WorkoutsInteractor { }

    private final class Router: WorkoutsRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var detailDelegates: [WorkoutTemplateDetailDelegate] = []

        func showWorkoutTrackerView() { shown.append("tracker") }

        func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) {
            shown.append("templateDetail")
            detailDelegates.append(delegate)
        }
    }

    /// A workout opened from the library belongs to no mesocycle, so it must not be attributed to
    /// one — that would credit it to whatever mesocycle the user happens to be running.
    @Test("Test A Library Workout Opens Detached From Any Program")
    func testALibraryWorkoutOpensDetachedFromAnyMesocycle() {
        let router = Router()
        let presenter = WorkoutsPresenter(interactor: Interactor(), router: router)

        presenter.onWorkoutPressed(workout: TrainingTabFixture.template("Push"), mesocycle: nil)

        #expect(router.detailDelegates.first?.workoutTemplate.name == "Push")
        #expect(router.detailDelegates.first?.mesocycleId == nil)
        #expect(router.detailDelegates.first?.isDeloadCycle == false)
    }

    /// A mesocycle's day picked from the library starts on its own, but the detail screen is told
    /// whose day it is, so editing goes to the mesocycle rather than into the library.
    @Test("Test A Mesocycle Day Opens On Its Own But Knows Its Mesocycle")
    func testAMesocycleDayOpensOnItsOwnButKnowsItsMesocycle() {
        let router = Router()
        let presenter = WorkoutsPresenter(interactor: Interactor(), router: router)
        let block = TrainingTabFixture.mesocycle("Block", id: "m1")

        presenter.onWorkoutPressed(workout: TrainingTabFixture.template("Push"), mesocycle: block)

        #expect(router.detailDelegates.first?.mesocycleId == nil)
        #expect(router.detailDelegates.first?.mesocycle?.id == "m1")
    }

    @Test("Test Starting The Opened Workout Shows The Tracker")
    func testStartingTheOpenedWorkoutShowsTheTracker() async {
        let router = Router()
        let presenter = WorkoutsPresenter(interactor: Interactor(), router: router)
        presenter.onWorkoutPressed(workout: TrainingTabFixture.template("Push"), mesocycle: nil)

        router.detailDelegates.first?.onStartWorkoutPressed?()
        await TestManagers.eventually { router.shown.contains("tracker") }

        #expect(router.shown == ["templateDetail", "tracker"])
    }

    /// The screen logs itself; the list it embeds no longer does, so a visit counts once.
    @Test("Test The Screen Is Tracked Under Its Own Name")
    func testTheScreenIsTrackedUnderItsOwnName() {
        let interactor = Interactor()
        let presenter = WorkoutsPresenter(interactor: interactor, router: Router())

        presenter.onViewAppear()
        presenter.onViewDisappear()

        #expect(interactor.trackedScreenEventNames == ["WorkoutsView_Appear"])
        #expect(interactor.trackedEventNames == ["WorkoutsView_Disappear"])
    }
}

/// A row in the list of mesocycles the user is not currently running.
@MainActor
struct MesocycleGroupPresenterTests {

    private final class Interactor: SpyGlobalInteractor, MesocycleDisclosureGroupInteractor { }

    private final class Router: MesocycleDisclosureGroupRouter {
        func showShareToFollowerView(delegate: ShareToFollowerDelegate) { }
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var editDelegates: [EditMesocycleDelegate] = []

        func showEditMesocycleView(delegate: EditMesocycleDelegate) { editDelegates.append(delegate) }
    }

    /// The row expands to show a mesocycle's days, and pressing it opens that same mesocycle — not
    /// whichever one the list last handled.
    @Test("Test Pressing The Row Opens Its Own Program")
    func testPressingTheRowOpensItsOwnMesocycle() {
        let router = Router()
        let presenter = MesocycleDisclosureGroupPresenter(interactor: Interactor(), router: router)

        presenter.onSavedMesocyclePressed(TrainingTabFixture.mesocycle("Upper Lower", id: "ul"))

        #expect(router.editDelegates.first?.mesocycle.id == "ul")
    }
}
