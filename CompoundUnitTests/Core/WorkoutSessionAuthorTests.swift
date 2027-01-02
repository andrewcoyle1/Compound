//
//  WorkoutSessionAuthorTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 22/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Who a workout is shown as written by.
///
/// The detail screen's header used to be handed `UserModel.mock`, so every session — the reader's
/// own and a stranger's from the feed alike — was attributed to a fictional user, whose profile
/// opened on a tap. The author is read from the session now, and stays unknown when it cannot be.
@MainActor
struct WorkoutSessionAuthorTests {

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
        var currentUser: UserModel?
        var users: [String: UserModel] = [:]
        private(set) var userLookups: [String] = []

        func getUser(userId: String) async throws -> UserModel {
            userLookups.append(userId)
            guard let user = users[userId] else { throw URLError(.fileDoesNotExist) }
            return user
        }

        func saveWorkoutSession(_ session: WorkoutSessionModel) async throws { }
        func getPreference(templateId: String) -> ExerciseUnitPreference {
            ExerciseUnitPreference(exerciseModelId: templateId)
        }
        func setPreference(weightUnit: ExerciseWeightUnit?, distanceUnit: ExerciseDistanceUnit?, for templateId: String) { }
        func deleteWorkoutSession(id: String) async throws { }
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

        // Unguarded on purpose: the test target has no `-DDEV`, so a `#if DEV || MOCK` stub
        // disappears while the protocol requirement stays.
        func showDevSettingsView() { }
        func showBlockEndView() { }
        func showWorkoutTrackerView() { }
        func showExercisesPickerView(delegate: ExercisesPickerDelegate) { }
        func showSessionStartTimeView(date: Binding<Date>, onSave: @escaping () -> Void) { }
        func showSessionDurationView(hours: Binding<Int>, minutes: Binding<Int>, onSave: @escaping () -> Void) { }
    }

    private struct Screen {
        let presenter: WorkoutSessionDetailPresenter
        let interactor: Interactor
    }

    private func makeScreen(user: UserModel?) -> Screen {
        let interactor = Interactor()
        interactor.currentUser = user
        return Screen(
            presenter: WorkoutSessionDetailPresenter(interactor: interactor, router: Router()),
            interactor: interactor
        )
    }

    private var session: WorkoutSessionModel {
        WorkoutSessionModel(
            id: "session-1",
            authorId: "author-1",
            name: "Push Day",
            dateCreated: Date(timeIntervalSince1970: 1_000_000),
            exercises: []
        )
    }

    @Test("Test The Author Is The User Who Logged The Workout")
    func testTheAuthorIsTheUserWhoLoggedTheWorkout() async {
        let screen = makeScreen(user: UserModel(userId: "reader-1"))
        screen.interactor.users["author-1"] = UserModel(userId: "author-1", firstName: "Alex")

        await screen.presenter.loadAuthor(for: session)

        #expect(screen.presenter.author?.userId == "author-1")
        #expect(screen.interactor.userLookups == ["author-1"])
    }

    /// Their own workout needs no lookup — the signed-in user is already to hand.
    @Test("Test Your Own Workout Reads The Author You Already Have")
    func testYourOwnWorkoutReadsTheAuthorYouAlreadyHave() async {
        let screen = makeScreen(user: UserModel(userId: "author-1", firstName: "Alex"))

        await screen.presenter.loadAuthor(for: session)

        #expect(screen.presenter.author?.userId == "author-1")
        #expect(screen.interactor.userLookups.isEmpty)
    }

    /// "Left shoulder twinged" is a reminder, not a caption.
    @Test("Test A Note Is Shown Only To Its Author")
    func testANoteIsShownOnlyToItsAuthor() {
        let author = makeScreen(user: UserModel(userId: "author-1")).presenter
        #expect(author.shownNote("Felt heavy", sessionAuthorId: "author-1") == "Felt heavy")
        #expect(author.shownNote("", sessionAuthorId: "author-1") == nil)
        for reader in [UserModel(userId: "reader-1"), nil] {
            #expect(makeScreen(user: reader).presenter.shownNote("Felt heavy", sessionAuthorId: "author-1") == nil)
        }
    }

    /// An author who cannot be read stays unknown, so no name is shown rather than the wrong one.
    @Test("Test An Unreadable Author Stays Unknown")
    func testAnUnreadableAuthorStaysUnknown() async {
        let screen = makeScreen(user: UserModel(userId: "reader-1"))

        await screen.presenter.loadAuthor(for: session)

        #expect(screen.presenter.author == nil)
    }
}
