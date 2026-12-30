//
//  TrainingAccessoryPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// The workout's bar over the tabs: the exercise it was left on, what comes next, and its rest.
@MainActor
struct TrainingAccessoryPresenterTests {

    private final class Interactor: SpyGlobalInteractor, TrainingAccessoryInteractor {
        var activeSession: WorkoutSessionModel?
        var restEndTime: Date?
        var restStartedAt: Date?
        var focusId: String?

        func loadScreenState(sessionId: String) -> ActiveWorkoutScreenState {
            var state = ActiveWorkoutScreenState(sessionId: sessionId)
            state.focusExerciseId = focusId
            return state
        }
    }

    private final class Router: TrainingAccessoryRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var opened = 0
        func showWorkoutTrackerView() { opened += 1 }
    }

    private struct Screen {
        let presenter: TrainingAccessoryPresenter
        let interactor: Interactor
        let router: Router
    }

    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func exercise(_ id: String, logged: Int, of count: Int) -> WorkoutExerciseModel {
        WorkoutExerciseModel(
            id: id, authorId: "author-1", templateId: "t-\(id)", name: id, trackingMode: .weightReps, index: 1,
            sets: (1...count).map {
                WorkoutSetModel(
                    id: "\(id)-\($0)", authorId: "author-1", index: $0, reps: 8, weightKg: 60, isWarmup: false,
                    completedAt: $0 <= logged ? start : nil, dateCreated: start
                )
            }
        )
    }

    private func makeScreen(_ exercises: [WorkoutExerciseModel]) -> Screen {
        let interactor = Interactor()
        interactor.activeSession = WorkoutSessionModel(
            id: "session-1", authorId: "author-1", name: "Pull Day", dateCreated: start, exercises: exercises
        )
        let router = Router()
        return Screen(presenter: TrainingAccessoryPresenter(interactor: interactor, router: router), interactor: interactor, router: router)
    }

    @Test func itNamesTheSetThatComesNext() {
        let screen = makeScreen([exercise("Row", logged: 2, of: 4), exercise("Curl", logged: 0, of: 3)])
        #expect(screen.presenter.title == "Row")
        #expect(screen.presenter.detail == "Set 3 of 4")

        // The exercise the tracker was left on, not the first with sets left.
        screen.interactor.focusId = "Curl"
        #expect(screen.presenter.title == "Curl")
        #expect(screen.presenter.detail == "Set 1 of 3")
    }

    @Test func restingItSaysWhatFollows() {
        let screen = makeScreen([exercise("Row", logged: 2, of: 4)])
        let end = Date().addingTimeInterval(60)
        screen.interactor.restEndTime = end
        screen.interactor.restStartedAt = end.addingTimeInterval(-120)

        #expect(screen.presenter.detail == "then set 3")
        #expect(screen.presenter.rest == end.addingTimeInterval(-120)...end)
        screen.interactor.restEndTime = Date().addingTimeInterval(-1)
        #expect(screen.presenter.rest == nil)
    }

    @Test func withNothingLeftItNamesTheWorkout() {
        let screen = makeScreen([exercise("Row", logged: 2, of: 2)])
        #expect(screen.presenter.title == "Pull Day")
        #expect(screen.presenter.detail == "every set is done")

        screen.presenter.reopenActiveSession()
        #expect(screen.router.opened == 1)
    }
}
