//
//  TodayRacePlanTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

@MainActor
@Suite("The training plan on Today")
struct TodayRacePlanTests {

    private let plan = RacePlanSpyInteractor()
    private let wording = PlanWording(locale: Locale(identifier: "en_US"))

    private func today(on day: String = RacePlanSpyInteractor.today) throws -> TodayRacePlan {
        let racePlan = try #require(plan.racePlan)
        let shown = plan.shownWeek(try #require(racePlan.week(of: day)), of: racePlan)
        let thresholds = try #require(racePlan.record.thresholds?.planThresholds)
        return TodayRacePlan(shown, tomorrow: shown, today: day, thresholds: thresholds, wording: wording, hasProposal: false)
    }

    private func moments(_ today: TodayRacePlan, _ change: (inout TodayMoments.Input) -> Void = { _ in }) -> TodayMoments {
        var input = TodayMoments.Input(training: .planned(name: "Push"), cardio: today.cardio, liftWaits: today.liftWaits)
        change(&input)
        return TodayMoments.build(input, now: RacePlanSpyInteractor.now)
    }

    private func opening(_ moments: TodayMoments, isComplete: Bool = false) -> TodayMoment? {
        moments.opening(isUnderWay: false, isComplete: isComplete, isNew: false, now: RacePlanSpyInteractor.now.addingTimeInterval(5 * 3600))
    }

    @Test("Today's ride is said with its length, its workout and its target")
    func ride() throws {
        let cardio = try #require(try today().cardio.first)
        #expect(cardio.sport == .ride)
        #expect(cardio.title == "Ride for 50 minutes")
        #expect(cardio.lines.first == "Threshold repeats")
        #expect(cardio.lines.last?.hasSuffix("191 to 221 W") == true)
        #expect(cardio.delegate == plan.delegate(2))
    }

    @Test("An hour and more is said whole")
    func lengths() {
        #expect(wording.invitation(.run, 60) == "Run for an hour")
        #expect(wording.invitation(.ride, 135) == "Ride for 2:15 hours")
    }

    @Test("The day opens on the ride, and the lift waits for tomorrow")
    func opensOnTheRide() throws {
        let today = try today()
        #expect(today.liftWaits)
        #expect(today.liftNote?.title == "Lift tomorrow")
        #expect(opening(moments(today))?.isCardio == true)
        #expect(moments(today).all.last?.kind == .workout)
    }

    @Test("With all the rest done, a ride still to go is what is next")
    func completeButForTheRide() throws {
        #expect(opening(moments(try today()), isComplete: true)?.isCardio == true)
    }

    @Test("Once the ride is done, the day doesn't ask for the lift the plan has tomorrow")
    func afterTheRide() async throws {
        plan.train(1, in: RacePlanSpyInteractor.monday...RacePlanSpyInteractor.monday)
        let day = moments(try today()) { $0.isTrainingOnly = true }
        #expect(opening(day)?.isCardio == true)
        #expect(opening(day)?.isDone == true)
        #expect(try today().cardio.first?.title == "You rode for 50 minutes")
    }

    @Test("On a lifting day both are there, and the lift keeps its place")
    func liftingDay() throws {
        let today = try today(on: "2027-03-11")
        #expect(!today.liftWaits)
        #expect(today.liftNote == nil)
        #expect(today.cardio.map(\.sport) == [.swim, .run])
        #expect(!moments(today).all.contains { $0.waits })
    }

    @Test("A light lift says why: the plan's week, or how someone is")
    func lightLift() throws {
        #expect(try today(on: RacePlanSpyInteractor.monday).liftNote?.isLight != true)
        plan.planWeeks = [PlanWeekRecord(
            planId: "plan-1", userId: "me", monday: RacePlanSpyInteractor.monday,
            sore: [PlanSoreSpot(area: .known(.calf), pain: 4, isWorse: false)]
        )]
        let sore = try #require(try today(on: RacePlanSpyInteractor.monday).liftNote)
        #expect(sore.isLight)
        #expect(sore.detail == "Because of how you are this week.")

        plan.planWeeks = []
        let day = try #require(plan.racePlan?.weeks.lazy.flatMap(\.week.sessions).first { $0.kind == .lift && $0.effort == .light }?.day)
        #expect(try today(on: day).liftNote?.detail == "Your legs have other work this week.")
    }

    @Test("A session left out is not asked for")
    func leftOut() throws {
        plan.planWeeks = [PlanWeekRecord(planId: "plan-1", userId: "me", monday: RacePlanSpyInteractor.monday, skipped: [2])]
        #expect(try today().cardio.isEmpty)
        #expect(!(try today().bars.contains { $0.id == 2 }))
    }

    @Test("Without a plan the day is what it was")
    func noPlan() {
        let day = TodayMoments.build(TodayMoments.Input(training: .planned(name: "Push")), now: RacePlanSpyInteractor.now)
        #expect(!day.all.contains { $0.isCardio || $0.waits })
    }
}
