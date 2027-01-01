//
//  TodaySetUpTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// Setting up on Today, the first log, and the offer of an account.
@MainActor
struct TodaySetUpTests {

    private final class Clock {
        var time = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 16, minute: 30)) ?? .distantPast
        func addDays(_ days: Double) { time = time.addingTimeInterval(days * 86_400) }
    }

    @MainActor
    private struct Screen {
        let presenter: TodayPresenter
        let interactor: TodayPresenterTests.Interactor
        let router: TodayPresenterTests.Router
        let clock: Clock

        var opensOn: TodayMoment.Kind? {
            presenter.shownMoment(of: presenter.moments, delegate: TodayDelegate())?.kind
        }
    }

    private func makeScreen(user: UserModel = UserModel(userId: "me", isAnonymous: true)) -> Screen {
        let interactor = TodayPresenterTests.Interactor()
        interactor.currentUser = user
        interactor.currentDietPlan = nil
        let router = TodayPresenterTests.Router()
        let clock = Clock()
        let presenter = TodayPresenter(
            interactor: interactor, router: router, defaults: TestManagers.scratchDefaults("set-up"), now: { clock.time }
        )
        return Screen(presenter: presenter, interactor: interactor, router: router, clock: clock)
    }

    private var ready: UserModel {
        UserModel(
            userId: "me",
            isAnonymous: true,
            submittedDateOfBirth: Date(timeIntervalSince1970: 0),
            submittedGender: .female,
            submittedHeightCentimeters: 170,
            submittedWeightKilograms: 65,
            submittedDailyActivityLevel: .light,
            submittedFavouriteGymProfileId: "gym"
        )
    }

    // MARK: - The plates

    @Test("Test What Is Saved Says Which Plates Are On")
    func testProgress() {
        let none = SetUpProgress(user: UserModel(userId: "me"), hasGoal: false, hasPlan: false, hasPickedFood: false)
        #expect(none.done.isEmpty)
        #expect(none.next == .you)
        #expect(none.words == "0 of 5, set up when you like")

        let some = SetUpProgress(user: ready, hasGoal: false, hasPlan: true, hasPickedFood: false)
        #expect(some.done == [.you, .gym, .plan])
        #expect(some.next == .goal)
        #expect(some.words == "Two plates to go")

        let all = SetUpProgress(user: ready, hasGoal: true, hasPlan: true, hasPickedFood: true)
        #expect(all.isLoaded)
        #expect(all.next == nil)
    }

    @Test("Test Each Plate Opens Its Own Screen")
    func testDestinations() throws {
        let screen = makeScreen()
        screen.presenter.onSetUpPressed(.you)
        screen.presenter.onSetUpPressed(.gym)
        screen.presenter.onSetUpPressed(.plan)
        #expect(screen.router.shown == ["aboutYou", "gymPick", "pickProgram"])

        screen.presenter.onSetUpPressed(.goal)
        screen.presenter.onSetUpPressed(.food)
        let goal = try #require(screen.router.planDelegates.first)
        let food = try #require(screen.router.planDelegates.last)
        #expect(goal.opensGoal && goal.needsGoal)
        #expect(food.opensSplit && !food.opensGoal)
    }

    @Test("Test Food Is On Only Once There Is A Plan To Eat By")
    func testFood() {
        let screen = makeScreen()
        screen.presenter.onSetUpPressed(.food)
        #expect(screen.presenter.setUp?.done.contains(.food) == false)
        screen.interactor.currentDietPlan = DietPlan.fixture(createdAt: .distantPast)
        #expect(screen.presenter.setUp?.done.contains(.food) == true)
    }

    // MARK: - Only here to train

    @Test("Test Only Here To Train Leaves Food And Weight Out Of The Day")
    func testTrainingOnly() async {
        let screen = makeScreen()
        #expect(screen.presenter.offersTrainingOnly(on: .you))
        #expect(!screen.presenter.offersTrainingOnly(on: .gym))

        screen.presenter.onTrainingOnlyPressed()
        #expect(await TestManagers.eventually { screen.interactor.isTrainingOnly })

        #expect(screen.presenter.setUp?.offered == [.gym, .plan])
        #expect(screen.presenter.setUp?.next == .gym)
        let kinds = screen.presenter.moments.all.map(\.kind)
        let asksForFood = kinds.contains { kind in
            if case .nextMeal = kind { true } else { false }
        }
        #expect(!kinds.contains(.weighIn) && !asksForFood)
        #expect(!screen.presenter.checklist.items.contains { $0.kind == .nutrition || $0.kind == .weighIn })
        #expect(screen.presenter.dueCheckInWeekStart == nil)

        #expect(screen.presenter.showsFoodOff)
        screen.presenter.onFoodOffHidden()
        #expect(!screen.presenter.showsFoodOff)
    }

    @Test("Test A Weigh-In Made Anyway Still Shows")
    func testWeighInAnyway() {
        let now = Date()
        let input = TodayMoments.Input(weighInTimes: [now], isTrainingOnly: true)
        #expect(TodayMoments.build(input, now: now).all.contains { $0.kind == .weighIn && $0.isDone })
    }

    // MARK: - On the day

    @Test("Test A New Account's Day Opens On Setting Up, A Workout Under Way Before It")
    func testOpens() {
        let screen = makeScreen()
        #expect(screen.opensOn == .setUp)
        screen.interactor.activeSession = DashboardFixture.session(id: "now", on: screen.clock.time, finished: false)
        #expect(screen.opensOn != .setUp)
    }

    @Test("Test Put Off Twice, It Waits Without Being Opened On")
    func testLater() {
        let screen = makeScreen()
        screen.presenter.onSetUpLaterPressed()
        #expect(screen.opensOn != .setUp)

        screen.clock.addDays(1)
        #expect(screen.opensOn == .setUp)
        screen.presenter.onSetUpLaterPressed()

        screen.clock.addDays(1)
        #expect(screen.opensOn != .setUp)
        #expect(screen.presenter.moments.all.contains { $0.kind == .setUp })
    }

    @Test("Test Finished, It Is Gone For Good")
    func testDone() async {
        let screen = makeScreen()
        await screen.presenter.onSetUpDonePressed()
        #expect(screen.interactor.setUpCompleteCount == 1)
        #expect(screen.presenter.setUp == nil)
        #expect(!screen.presenter.moments.all.contains { $0.kind == .setUp })
    }

    @Test("Test A Finish That Fails Says So, And Can Be Tried Again")
    func testDoneFails() async {
        let screen = makeScreen()
        screen.interactor.setUpError = URLError(.unknown)
        await screen.presenter.onSetUpDonePressed()
        #expect(screen.router.alertTitles.count == 1)
        #expect(screen.presenter.setUp != nil)

        screen.interactor.setUpError = nil
        await screen.presenter.onSetUpDonePressed()
        #expect(screen.interactor.setUpCompleteCount == 1)
        #expect(screen.presenter.setUp == nil)
    }

    // MARK: - The first log

    @Test("Test What Was Picked On The First Screen Opens Once")
    func testFirstLog() {
        let screen = makeScreen()
        screen.interactor.firstLog = .weight
        screen.presenter.onOpeningFinished()
        screen.presenter.onOpeningFinished()
        #expect(screen.router.shown == ["logWeight"])

        screen.interactor.firstLog = .look
        #expect(!screen.presenter.openFirstLog())
        #expect(screen.router.shown == ["logWeight"])
    }

    // MARK: - An account

    @Test("Test An Account Is Offered Once There Is Something To Lose")
    func testAccountOffer() {
        let screen = makeScreen()
        #expect(!screen.presenter.offersAccount)
        screen.interactor.workoutSessions = [
            DashboardFixture.session(id: "a", on: screen.clock.time),
            DashboardFixture.session(id: "b", on: screen.clock.time)
        ]
        #expect(screen.presenter.offersAccount)

        screen.interactor.activeSession = DashboardFixture.session(id: "now", on: screen.clock.time, finished: false)
        #expect(!screen.presenter.offersAccount)
        screen.interactor.activeSession = nil

        screen.interactor.currentUser = UserModel(userId: "me", isAnonymous: false)
        #expect(!screen.presenter.offersAccount)
    }

    @Test("Test The Offer Comes Back Once, A Week Later")
    func testAccountOfferTwice() {
        let screen = makeScreen()
        screen.interactor.workoutSessions = [
            DashboardFixture.session(id: "a", on: screen.clock.time),
            DashboardFixture.session(id: "b", on: screen.clock.time)
        ]
        screen.presenter.onAccountOfferDismissed()
        #expect(!screen.presenter.offersAccount)
        screen.clock.addDays(8)
        #expect(screen.presenter.offersAccount)

        screen.presenter.onAccountOfferPressed()
        #expect(screen.router.shown == ["auth"])
        screen.clock.addDays(30)
        #expect(!screen.presenter.offersAccount)
    }
}
