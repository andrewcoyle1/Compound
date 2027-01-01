//
//  HabitSetUpPresenterTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

@MainActor
struct HabitSetUpPresenterTests {

    private final class Interactor: SpyGlobalInteractor, HabitSetUpInteractor {
        var trainingHabit: TrainingHabit?
        var currentUser: UserModel? = UserModel(userId: "me")
        var workoutSessions: [WorkoutSessionModel] = []
        private(set) var isOffered = false
        private(set) var saved: [TrainingHabit?] = []
        private(set) var kept = 0
        var mayRemind = true
        func markTrainingDaysOffered() { isOffered = true }
        func setTrainingHabit(_ habit: TrainingHabit?) async throws { saved.append(habit) }
        func keepTrainingHabit() async { kept += 1 }
        func allowsReminders() async -> Bool { mayRemind }
    }

    private final class Router: HabitSetUpRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var pages: [HabitSetUpPage] = []
        private(set) var backs = 0
        private(set) var closes = 0
        private(set) var alerts: [String] = []
        func showHabitSetUpPage(_ page: HabitSetUpPage, presenter: HabitSetUpPresenter) { pages.append(page) }
        func dismissLastScreen() { backs += 1 }
        func dismissEnvironment() { closes += 1 }
        func showSimpleAlert(title: String, subtitle: String?) { alerts.append(title) }
    }

    private let interactor = Interactor()
    private let router = Router()

    private func presenter(_ page: HabitSetUpPage = .when) -> HabitSetUpPresenter {
        HabitSetUpPresenter(interactor: interactor, router: router, delegate: HabitSetUpDelegate(page: page))
    }

    @Test("The offer is made once, and starts from their goal")
    func offer() async {
        let presenter = presenter(.offer)
        presenter.onViewAppear(.offer)
        #expect(interactor.isOffered)
        #expect(presenter.days == [1, 3, 5])

        presenter.onDayPressed(5)
        await presenter.onWhenDone()
        #expect(router.pages == [.who])
        await presenter.save()

        #expect(interactor.saved.first??.days == [1, 3])
        #expect(interactor.saved.first??.identity == "who trains 2 times a week")
        #expect(interactor.saved.first??.reminds == true)
        #expect(router.closes == 1)
    }

    @Test("One day always stays")
    func oneDay() {
        let presenter = presenter()
        for day in 1...7 where presenter.days.contains(day) { presenter.onDayPressed(day) }
        #expect(presenter.days.count == 1)
    }

    @Test("Without leave to notify it says so, and saves the next time")
    func noPermission() async {
        interactor.mayRemind = false
        let presenter = presenter()
        await presenter.save()
        #expect(interactor.saved.isEmpty)
        #expect(!presenter.reminds)
        #expect(router.alerts == ["Notifications Are Off"])
        await presenter.save()
        #expect(interactor.saved.count == 1)
    }

    @Test("After misses: another moment, the same one, or fewer days")
    func wrongTime() async {
        interactor.trainingHabit = TrainingHabit(days: [1, 3, 5], cue: TrainingHabit.Cue.afterWork.words, minutes: 1_050, reminds: true)
        let presenter = presenter(.wrongTime)
        presenter.onChoicePressed(.cue(.lunch))
        await presenter.onWrongTimeDone()
        #expect(interactor.saved.last??.cue == "At lunch")
        presenter.onChoicePressed(.keep)
        await presenter.onWrongTimeDone()
        #expect(interactor.kept == 1)
        presenter.onChoicePressed(.fewerDays)
        await presenter.onWrongTimeDone()
        #expect(router.pages == [.when])
    }

    @Test("Stopping gives the days up")
    func stop() async {
        interactor.trainingHabit = TrainingHabit(days: [1], cue: "After work", minutes: 1_050)
        await presenter().onStopPressed()
        #expect(interactor.saved.count == 1 && interactor.saved[0] == nil)
    }
}
