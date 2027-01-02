//
//  TipRulesTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// When each tip helps.
@MainActor
struct TipRulesTests {

    private let now = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 20, hour: 9)) ?? .now

    private func day(_ offset: Int) -> Date { Calendar.current.date(byAdding: .day, value: offset, to: now) ?? now }

    @Test("Test Nobody Gets A Tip In Their First Week")
    func testFirstWeek() {
        #expect(!TipRules.isPastFirstWeek(joined: nil, now: now))
        #expect(!TipRules.isPastFirstWeek(joined: day(-6), now: now))
        #expect(TipRules.isPastFirstWeek(joined: day(-7), now: now))
    }

    @Test("Test A Lighter Day Is Told Of The Day After A Skip, To Somebody Who Never Asked For One")
    func testLighterDay() {
        func skip(_ offset: Int) -> [CycleSkip] {
            [CycleSkip(mesocycleIndex: 0, cycleIndex: 0, position: 0, templateId: "t", date: day(offset))]
        }
        #expect(TipRules.isLighterDayDue(skips: skip(-1), hasAskedForLighter: false, now: now))
        #expect(!TipRules.isLighterDayDue(skips: skip(0), hasAskedForLighter: false, now: now))
        #expect(!TipRules.isLighterDayDue(skips: skip(-2), hasAskedForLighter: false, now: now))
        #expect(!TipRules.isLighterDayDue(skips: skip(-1), hasAskedForLighter: true, now: now))
    }

    private func breakfast(_ offset: Int, foods: [String] = ["oats", "berries"]) -> MealLogModel {
        let date = day(offset)
        return MealLogModel(mealId: "\(offset)", authorId: "me", dayKey: date.dayKey, date: date, items: foods.map {
            MealItemModel(itemId: $0, sourceType: .ingredient, sourceId: $0, displayName: $0, amount: 50, unit: "g", nutrients: [.calories: 100])
        })
    }

    @Test("Test The Widget Is Told Of The Third Time A Meal Is Logged")
    func testHomeScreenLog() {
        let today = breakfast(0)
        func times(_ meals: [MealLogModel], hasWidget: Bool = false, of meal: MealLogModel? = nil) -> Int? {
            TipRules.timesForHomeScreenLog(meal: meal ?? today, meals: meals, hasWidget: hasWidget, now: now)
        }
        #expect(times([today, breakfast(-1)]) == nil)
        #expect(times([today, breakfast(-1), breakfast(-2)]) == 3)
        #expect(times([today, breakfast(-1), breakfast(-2), breakfast(-3)]) == 4)
        #expect(times([today, breakfast(-1), breakfast(-2)], hasWidget: true) == nil)
        #expect(times([today, breakfast(-1), breakfast(-2, foods: ["eggs", "toast"])]) == nil)
        #expect(times([breakfast(-1), breakfast(-2), breakfast(-3)], of: breakfast(-1)) == nil)
    }

    @Test("Test Keeping A Workout Private Is Told To Somebody With A Follower Who Never Did")
    func testPrivateWorkout() {
        var kept = WorkoutSessionModel.mock
        kept.isKeptPrivate = true
        #expect(TipRules.isPrivateWorkoutDue(hasFollower: true, sessions: [.mock]))
        #expect(!TipRules.isPrivateWorkoutDue(hasFollower: false, sessions: []))
        #expect(!TipRules.isPrivateWorkoutDue(hasFollower: true, sessions: [.mock, kept]))
    }

    // MARK: - On Today

    private func today(_ interactor: TodayPresenterTests.Interactor, _ router: TodayPresenterTests.Router? = nil) -> TodayPresenter {
        TodayPresenter(interactor: interactor, router: router ?? .init(), defaults: TestManagers.scratchDefaults("tips"), now: { now })
    }

    @Test("Test The Widget Tip Waits For The News, And Goes Once It Is Used")
    func testTheTipWaitsForTheNews() async {
        let interactor = TodayPresenterTests.Interactor()
        let router = TodayPresenterTests.Router()
        interactor.mayOfferTips = true
        interactor.userMeals = [breakfast(0), breakfast(-1), breakfast(-2)]
        interactor.news = .sample
        let presenter = today(interactor, router)

        await presenter.updateHomeScreenLogTip(for: breakfast(0))
        #expect(presenter.timesForTip(breakfast(0)) == nil)

        presenter.onWhatsNewClosed()
        await presenter.updateHomeScreenLogTip(for: breakfast(0))
        #expect(presenter.timesForTip(breakfast(0)) == 3)
        #expect(interactor.tipsDue == [.homeScreenLog])

        presenter.onHowToAddWidgetPressed()
        #expect(interactor.tipsRetired == [.homeScreenLog])
        #expect(router.shown == ["addWidget"])

        interactor.hasWidget = true
        await presenter.updateHomeScreenLogTip(for: breakfast(0))
        #expect(presenter.timesForTip(breakfast(0)) == nil)
    }

    @Test("Test The Banner Waits While A Workout Runs, And Goes Once It Is Opened")
    func testTheBannerWaits() {
        let interactor = TodayPresenterTests.Interactor()
        let router = TodayPresenterTests.Router()
        interactor.news = .sample
        interactor.activeSession = .mock
        let presenter = today(interactor, router)
        #expect(presenter.whatsNews == nil)

        interactor.activeSession = nil
        presenter.onWhatsNewShown()
        #expect(interactor.newsShown == [now])
        presenter.onWhatsNewPressed(.sample)
        #expect(router.shown == ["whatsNew"])
        #expect(presenter.whatsNews == nil)
    }
}
