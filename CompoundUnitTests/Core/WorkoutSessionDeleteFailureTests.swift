//
//  WorkoutSessionDeleteFailureTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The detail screen used to dismiss first and `try?` the delete, so a refused delete vanished
/// from view with no alert and came back later. It now stays and says so, once.
@MainActor
struct WorkoutSessionDeleteFailureTests {

    private final class Interactor: SpyGlobalInteractor, WorkoutSessionDetailInteractor {
        var trainingHabit: TrainingHabit?

        var workoutSessions: [WorkoutSessionModel] = []
        let canKeepWorkoutsPrivate = true
        func setKeptPrivate(_ isKept: Bool, _ session: WorkoutSessionModel) async throws { }

        func stravaAuthenticate() async throws { }

        func nextWeightKg(of exercise: WorkoutExerciseModel, with session: WorkoutSessionModel) async -> Double? { nil }

        func stravaQueueBackfill() -> Int { 0 }

        func stravaSyncPendingUploads() async { }
        var allExercises: [ExerciseModel] = []
        var gymProfiles: [GymProfileModel] = []
        var workoutGymProfile: GymProfileModel?
        var endedBlock: EndedBlock?
        var allWorkoutTemplates: [WorkoutTemplateModel] = []
        var activeSession: WorkoutSessionModel?
        func deleteActiveSession() throws { }
        func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?) async throws { }
        var workoutSettings = WorkoutSettings(authorId: "author-1")
        var currentWeightKilograms: Double?
        var currentUser: UserModel? = UserModel(userId: "author-1")

        func getUser(userId: String) async throws -> UserModel { throw URLError(.fileDoesNotExist) }
        func saveWorkoutSession(_ session: WorkoutSessionModel) async throws { }
        func getPreference(templateId: String) -> ExerciseUnitPreference {
            ExerciseUnitPreference(exerciseModelId: templateId)
        }
        func setPreference(weightUnit: ExerciseWeightUnit?, distanceUnit: ExerciseDistanceUnit?, for templateId: String) { }
        func deleteWorkoutSession(id: String) async throws { throw URLError(.notConnectedToInternet) }
        func workoutSessions(authoredBy authorId: String) -> [WorkoutSessionModel] { [] }
        var stravaIsConnected: Bool { false }
        func stravaUpdateActivity(_ activityId: Int, from session: WorkoutSessionModel) async throws { }
    }

    private final class Router: WorkoutSessionDetailRouter {
        private(set) var afterWorkouts: [AfterWorkout] = []
        func showAfterWorkoutView(delegate: AfterWorkoutDelegate) { afterWorkouts.append(delegate.after) }
        private(set) var coachContexts: [CoachContext] = []
        func showCoach(context: CoachContext) { coachContexts.append(context) }
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var alertTitles: [String] = []

        func showDevSettingsView() { }
        func showBlockEndView() { }
        func showWorkoutTrackerView() { }
        func showExercisesPickerView(delegate: ExercisesPickerDelegate) { }
        func showSessionStartTimeView(date: Binding<Date>, onSave: @escaping () -> Void) { }
        func showSessionDurationView(hours: Binding<Int>, minutes: Binding<Int>, onSave: @escaping () -> Void) { }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    @Test("Test A Failed Delete Alerts Once")
    func testAFailedDeleteAlertsOnce() async {
        let interactor = Interactor()
        let router = Router()
        let root = URL.temporaryDirectory.appending(path: "deleted-\(UUID().uuidString)")
        let presenter = WorkoutSessionDetailPresenter(interactor: interactor, router: router, deletedRoot: root)

        presenter.deleteSession(session: WorkoutSessionModel(id: "session-1", authorId: "author-1", name: "Push Day", dateCreated: Date(), exercises: []))

        #expect(await TestManagers.eventually(timeout: .seconds(5)) { !router.alertTitles.isEmpty })
        for _ in 0..<10 { await Task.yield() }
        #expect(router.alertTitles == ["Unable to Delete Workout"])
        #expect(interactor.trackedEventNames == ["WorkoutSessionDetailView_DeleteSession_Start", "WorkoutSessionDetailView_DeleteSession_Fail"])
        // It is still there, so it doesn't wait to be put back.
        #expect(DeletedWorkouts(userId: "author-1", root: root).all().isEmpty)
    }
}
