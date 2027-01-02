//
//  RacePlanPresenterTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

@MainActor
@Suite("The training plan's screens")
struct RacePlanPresenterTests {

    private let interactor = RacePlanSpyInteractor()
    private let router = RacePlanSpyRouter()
    private let now: () -> Date = { RacePlanSpyInteractor.now }

    private func session(_ index: Int) -> RacePlanSessionPresenter {
        RacePlanSessionPresenter(interactor: interactor, router: router, delegate: interactor.delegate(index), now: now)
    }

    private func week() -> RacePlanWeekPresenter {
        RacePlanWeekPresenter(
            interactor: interactor, router: router, weekId: interactor.weekId, defaults: TestManagers.scratchDefaults("race-plan"), now: now
        )
    }

    // MARK: - The whole plan

    @Test("It opens on this week, and counts the weeks to the race")
    func opensOnThisWeek() throws {
        let presenter = RacePlanPresenter(interactor: interactor, router: router, now: now)
        let plan = try #require(presenter.plan)
        #expect(presenter.place(in: plan) == 9)
        #expect(presenter.isThisWeek(at: 9, in: plan))
        #expect(presenter.toGo(in: plan)?.words == "weeks to the 70.3")
        presenter.onStep(1, in: plan)
        #expect(presenter.place(in: plan) == 10)
        presenter.onPicked(0)
        presenter.onStep(-1, in: plan)
        #expect(presenter.place(in: plan) == 0)
    }

    @Test("A plan stopped before its race is given up, not finished, and a failed stop says so")
    func stopping() async {
        let presenter = RacePlanPresenter(interactor: interactor, router: router, now: now)
        interactor.failure = .refused
        await presenter.stop()
        #expect(interactor.endedAs == nil)
        #expect(interactor.trackedEventNames.contains("RacePlan_Stop_Fail"))
        interactor.failure = nil
        await presenter.stop()
        #expect(interactor.endedAs == .abandoned)
    }

    // MARK: - A session

    @Test("Marked done, it counts toward the week, and can be taken back")
    func markingDone() async throws {
        let presenter = session(2)
        #expect(presenter.workout?.name == .threshold)
        #expect(presenter.canFinish)
        await presenter.onDonePressed()
        let done = try #require(interactor.cardioSessions.first)
        #expect(done.day == RacePlanSpyInteractor.today)
        #expect(done.minutes == 50)
        #expect(done.plannedIndex == 2)
        #expect(interactor.week?.matches.doneMinutes == 50)
        #expect(!presenter.canFinish)
        #expect(!presenter.canMove)
        await presenter.onNotDonePressed()
        #expect(interactor.cardioSessions.isEmpty)
    }

    @Test("Done early, it is saved for today and not for a day still to come")
    func doneEarly() async {
        await session(6).onDonePressed()
        #expect(interactor.cardioSessions.first?.day == RacePlanSpyInteractor.today)
        #expect(interactor.week?.planned(at: 6)?.done != nil)
    }

    @Test("Left out, then put back, nothing of it stays")
    func leavingOut() async {
        let presenter = session(2)
        await presenter.onLeaveOutPressed()
        #expect(interactor.planWeeks.first?.skipped == [2])
        #expect(presenter.planned?.isSkipped == true)
        await presenter.onLeaveOutPressed()
        #expect(interactor.planWeeks.first?.skipped == nil)
    }

    // MARK: - Moving

    @Test("It can go to any day left in its week, and back again")
    func moving() async {
        let presenter = RacePlanMovePresenter(interactor: interactor, router: router, delegate: interactor.delegate(2), now: now)
        #expect(presenter.days.map(\.day) == ["2027-03-10", "2027-03-11", "2027-03-12", "2027-03-13", "2027-03-14"])
        #expect(!presenter.canSave)
        presenter.onDayPressed("2027-03-12")
        await presenter.onSavePressed()
        #expect(interactor.planWeeks.first?.moved == [PlanMovedSession(index: 2, toDay: "2027-03-12")])
        #expect(interactor.week?.planned(at: 2)?.session.day == "2027-03-12")
        #expect(router.environmentDismissals == 1)

        let back = RacePlanMovePresenter(interactor: interactor, router: router, delegate: interactor.delegate(2), now: now)
        back.onDayPressed("2027-03-10")
        await back.onSavePressed()
        #expect(interactor.planWeeks.first?.moved == nil)
    }

    // MARK: - How someone is

    @Test("A sore spot is asked for by place, and eases the week")
    func soreness() async throws {
        let presenter = RacePlanHealthPresenter(interactor: interactor, router: router, weekId: interactor.weekId)
        presenter.onFeelingPressed(.sore)
        #expect(!presenter.canSave)
        presenter.onAreaPressed(.knee)
        presenter.pain = 4
        await presenter.onSavePressed()
        let content = try #require(interactor.week)
        #expect(content.record?.sore == [PlanSoreSpot(area: .known(.knee), pain: 4, isWorse: false)])
        // Only what loads a knee: the hard swim stays.
        #expect(content.matches.planned.filter { $0.session.effort == .hard }.map(\.session.kind) == [.swim])
        #expect(PlanHealthWords.all(for: content).map(\.isWarning) == [false])
        #expect(week().state(content) == "Knee, 4 of 10")
    }

    @Test("A sore shin stops the running and says to have it looked at")
    func boneCheck() async throws {
        let presenter = RacePlanHealthPresenter(interactor: interactor, router: router, weekId: interactor.weekId)
        presenter.onFeelingPressed(.sore)
        presenter.onAreaPressed(.shin)
        presenter.pain = 3
        await presenter.onSavePressed()
        let content = try #require(interactor.week)
        #expect(!content.matches.planned.contains { $0.session.kind == .run })
        let words = PlanHealthWords.all(for: content)
        #expect(words.first?.isWarning == true)
        #expect(words.first?.title == "Have your shin looked at")
    }

    @Test("Saying it is fine again puts the week back")
    func fineAgain() async {
        interactor.planWeeks = [PlanWeekRecord(
            planId: "plan-1", userId: "me", monday: RacePlanSpyInteractor.monday, illness: .known(.feverOrChest), skipped: [1]
        )]
        #expect(interactor.week?.plannedMinutes == 0)
        let presenter = RacePlanHealthPresenter(interactor: interactor, router: router, weekId: interactor.weekId)
        #expect(presenter.feeling == .ill)
        presenter.onFeelingPressed(.fine)
        await presenter.onSavePressed()
        #expect(interactor.week?.plannedMinutes == 415)
        #expect(interactor.planWeeks.first?.skipped == [1])
    }

    // MARK: - A test

    @Test("A swim test gives a pace, and its session is done")
    func swimTest() async throws {
        let week = try #require(interactor.racePlan?.weeks[1])
        let delegate = RacePlanSessionDelegate(weekId: week.id, index: 1)
        let presenter = RacePlanTestPresenter(interactor: interactor, router: router, delegate: delegate, now: now)
        #expect(presenter.sport == .swim)
        // At the old pace both efforts point back to it.
        #expect(presenter.result == 115)
        #expect(presenter.isSame)
        presenter.longer = 440
        presenter.shorter = 240
        #expect(presenter.result == 120)
        await presenter.onUsePressed()
        #expect(interactor.savedTests == [120])
        #expect(interactor.cardioSessions.first?.testResult == 120)
        #expect(interactor.cardioSessions.first?.day == week.week.sessions[1].day)
    }

    @Test("Efforts that can't both be right give nothing to use")
    func impossibleTest() async throws {
        let week = try #require(interactor.racePlan?.weeks[1])
        let presenter = RacePlanTestPresenter(
            interactor: interactor, router: router, delegate: RacePlanSessionDelegate(weekId: week.id, index: 1), now: now
        )
        presenter.longer = 200
        presenter.shorter = 240
        #expect(presenter.result == nil)
        await presenter.onUsePressed()
        #expect(interactor.savedTests.isEmpty)
    }

    // MARK: - A new plan

    @Test("Two low weeks offer a new plan, which says what was done and replaces the old one")
    func proposal() async {
        interactor.train(1, in: "2027-01-04"..."2027-02-08")
        interactor.train(0.5, in: "2027-02-15"..."2027-03-01")
        let presenter = RacePlanProposalPresenter(interactor: interactor, router: router, now: now)
        #expect(presenter.isOffered)
        #expect(presenter.title == "A plan that fits the last two weeks?")
        #expect(presenter.changes.count == 5)
        await presenter.onUsePressed()
        #expect(interactor.startedBecause == .behind)
        #expect(interactor.record?.races == TrainingPlanRecord.mock.races)
        #expect(interactor.record?.thresholds == TrainingPlanRecord.mock.thresholds)
    }

    @Test("Turned down, it stays away")
    func turnedDown() async {
        interactor.train(0.5, in: "2027-01-04"..."2027-03-01")
        #expect(interactor.racePlanProposal(today: RacePlanSpyInteractor.today) != nil)
        await RacePlanProposalPresenter(interactor: interactor, router: router, now: now).onKeepPressed()
        #expect(interactor.planWeeks.first?.declinedOn == RacePlanSpyInteractor.today)
        #expect(interactor.racePlanProposal(today: RacePlanSpyInteractor.today) == nil)
    }

    // MARK: - Making one

    @Test("A first plan asks for a race, and starts from the answers")
    func makingAPlan() async throws {
        interactor.record = nil
        let presenter = MakeRacePlanPresenter(interactor: interactor, router: router, now: now)
        #expect(presenter.isNew)
        #expect(!presenter.canGoOn)
        presenter.onAddRacePressed()
        var draft = try #require(presenter.raceDraft)
        draft.date = try #require(Date(dayKey: "2027-09-12"))
        presenter.onRaceDone(draft)
        for _ in 0..<4 { presenter.onNextPressed() }
        #expect(presenter.step == .summary)
        #expect(presenter.canGoOn)
        await presenter.onSavePressed()
        #expect(interactor.record?.races.map(\.day) == ["2027-09-12"])
        #expect(interactor.startedBecause == .answers)
        #expect(interactor.racePlan?.weeks.isEmpty == false)
    }

    @Test("A race next week gives no plan, and says why")
    func tooSoon() throws {
        interactor.record = nil
        let presenter = MakeRacePlanPresenter(interactor: interactor, router: router, now: now)
        presenter.onAddRacePressed()
        var draft = try #require(presenter.raceDraft)
        draft.date = try #require(Date(dayKey: "2027-03-21"))
        presenter.onRaceDone(draft)
        for _ in 0..<4 { presenter.onNextPressed() }
        #expect(!presenter.canGoOn)
        #expect(presenter.warnings.first?.title == "A race is too soon for a plan")
    }

    @Test("Changed answers start from what was really done")
    func startsFromDone() {
        interactor.train(0.5, in: "2027-02-08"..."2027-03-01")
        let presenter = MakeRacePlanPresenter(interactor: interactor, router: router, now: now)
        #expect(presenter.input.usualMinutes < 330)
        #expect(presenter.input.from == RacePlanSpyInteractor.today)
        #expect(!presenter.hasChanges)
    }

    @Test("A rest day holds nothing, and can't take a long session's day")
    func restDays() {
        let presenter = MakeRacePlanPresenter(interactor: interactor, router: router, now: now)
        presenter.onDayPressed(1, .rest)
        #expect(presenter.input.liftDays == [4])
        #expect(presenter.input.restDays == [1, 5])
        presenter.onDayPressed(7, .rest)
        #expect(router.alertTitles.count == 1)
        #expect(presenter.input.restDays == [1, 5])
        presenter.onDayPressed(7, .longRide)
        #expect(presenter.input.longRideDay == 7)
        #expect(presenter.input.longRunDay == 6)
        presenter.onDayPressed(5, .pool)
        #expect(presenter.input.restDays == [1])
    }

    // MARK: - Without a race

    @Test("With no race it asks for the sports, and only those are in the plan")
    func withoutARace() async throws {
        interactor.record = nil
        let presenter = MakeRacePlanPresenter(interactor: interactor, router: router, now: now)
        presenter.onForRacePressed(false)
        #expect(presenter.sports == [.swim, .ride, .run])
        for sport in [PlanSport.swim, .ride, .run] { presenter.onSportPressed(sport) }
        #expect(!presenter.canGoOn)
        presenter.onSportPressed(.run)
        presenter.onSportPressed(.ride)
        #expect(presenter.sports == [.ride, .run])
        #expect(presenter.dayUses == [.longRide, .longRun, .lift, .rest])
        for _ in 0..<4 { presenter.onNextPressed() }
        #expect(presenter.weeksWords == "52 weeks")
        #expect(presenter.longest(.swim) == 0)
        await presenter.onSavePressed()
        #expect(interactor.record?.races == [])
        #expect(interactor.record?.answers.sports == [.known(.ride), .known(.run)])
        #expect(interactor.racePlan?.isForRace == false)
    }

    @Test("Staying where they are keeps the hours level, and building up brings back the most they gave")
    func stayingSteady() {
        let presenter = MakeRacePlanPresenter(interactor: interactor, router: router, now: now)
        presenter.onForRacePressed(false)
        presenter.onSteadyPressed(true)
        presenter.onUsualStep(1)
        #expect(presenter.input.usualMinutes == 345)
        #expect(presenter.input.mostMinutes == 345)
        presenter.onSteadyPressed(false)
        #expect(presenter.input.mostMinutes == 540)
    }

    @Test("Going back to a race brings the races back, and nothing has changed")
    func backToARace() {
        let presenter = MakeRacePlanPresenter(interactor: interactor, router: router, now: now)
        presenter.onForRacePressed(false)
        #expect(presenter.hasChanges)
        presenter.onForRacePressed(true)
        #expect(!presenter.hasChanges)
        #expect(presenter.races.map(\.day) == ["2027-06-27"])
    }

    @Test("A plan without a race shows this week's hours, and ends finished after its year")
    func aYear() async throws {
        interactor.record = .mockWithoutRace
        let presenter = RacePlanPresenter(interactor: interactor, router: router, now: now)
        let plan = try #require(presenter.plan)
        #expect(plan.weeks.count == 52)
        #expect(presenter.toGo(in: plan)?.words == "hours planned this week")
        #expect(presenter.wording.span(from: "2027-01-04", to: "2028-01-02").contains("2028"))
        #expect(presenter.races(in: plan).isEmpty)
        #expect(!presenter.shows(.swim, in: plan))
        #expect(plan.weeks.allSatisfy { $0.week.toward == nil })

        let later = RacePlanPresenter(interactor: interactor, router: router) { Date(dayKey: "2028-01-10") ?? .now }
        #expect(later.toGo(in: plan) == nil)
        await later.stop()
        #expect(interactor.endedAs == .finished)
    }

    @Test("Falling behind without a race offers a plan for the same sports")
    func behindWithoutARace() async {
        interactor.record = .mockWithoutRace
        interactor.train(1, in: "2027-01-04"..."2027-02-08")
        interactor.train(0.4, in: "2027-02-15"..."2027-03-01")
        let presenter = RacePlanProposalPresenter(interactor: interactor, router: router, now: now)
        #expect(presenter.isOffered)
        #expect(presenter.staysTitle == "Your sports and days stay")
        await presenter.onUsePressed()
        #expect(interactor.record?.races == [])
        #expect(interactor.record?.answers.sports == TrainingPlanRecord.mockWithoutRace.answers.sports)
    }
}
