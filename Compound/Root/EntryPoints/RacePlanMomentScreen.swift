//
//  RacePlanMomentScreen.swift
//  Compound
//
//  The training plan at one moment, for screenshots and previews. Someone made up is in the middle of a plan, on a day
//  that stays the same whatever the date is.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum RacePlanMoment: String, CaseIterable {
    case plan = "STARTSCREEN_RACEPLAN_PLAN"
    case empty = "STARTSCREEN_RACEPLAN_NONE"
    case races = "STARTSCREEN_RACEPLAN_RACES"
    case nowStep = "STARTSCREEN_RACEPLAN_NOW"
    case days = "STARTSCREEN_RACEPLAN_DAYS"
    case you = "STARTSCREEN_RACEPLAN_YOU"
    case summary = "STARTSCREEN_RACEPLAN_SUMMARY"
    case week = "STARTSCREEN_RACEPLAN_WEEK"
    case eased = "STARTSCREEN_RACEPLAN_EASED"
    case session = "STARTSCREEN_RACEPLAN_SESSION"
    case move = "STARTSCREEN_RACEPLAN_MOVE"
    case swimTest = "STARTSCREEN_RACEPLAN_SWIM_TEST"
    case rideTest = "STARTSCREEN_RACEPLAN_RIDE_TEST"
    case health = "STARTSCREEN_RACEPLAN_HEALTH"
    case proposal = "STARTSCREEN_RACEPLAN_PROPOSAL"
    case today = "STARTSCREEN_RACEPLAN_TODAY"
    case todayDone = "STARTSCREEN_RACEPLAN_TODAY_DONE"
    case light = "STARTSCREEN_RACEPLAN_LIGHT"
    case lightWorkout = "STARTSCREEN_RACEPLAN_LIGHT_WORKOUT"
    case training = "STARTSCREEN_RACEPLAN_TRAINING"
    case noRace = "STARTSCREEN_RACEPLAN_NO_RACE"
    case yearSummary = "STARTSCREEN_RACEPLAN_YEAR_SUMMARY"
    case year = "STARTSCREEN_RACEPLAN_YEAR"
    case shareBar = "STARTSCREEN_RACEPLAN_SHARE_BAR"
    case shareRoad = "STARTSCREEN_RACEPLAN_SHARE_ROAD"
    case shareSports = "STARTSCREEN_RACEPLAN_SHARE_SPORTS"

    /// The card that the share screen opens on.
    var shareCard: RacePlanShareCard? {
        switch self {
        case .shareBar: .bar
        case .shareRoad: .road
        case .shareSports: .sports
        default: nil
        }
    }
}

struct RacePlanMomentScreen: View {
    let router: AnyRouter
    let moment: RacePlanMoment

    /// The sample with the plan switched on, which the Mock app itself doesn't have.
    @State private var interactor: CoreInteractor?

    var body: some View {
        if let interactor {
            screen(interactor)
        } else {
            ProgressView().task { interactor = await RacePlanSample.make(for: moment) }
        }
    }

    @ViewBuilder
    private func screen(_ interactor: CoreInteractor) -> some View {
        let builder = CoreBuilder(interactor: interactor)
        let core = CoreRouter(router: router, builder: builder)
        let now: () -> Date = { RacePlanSample.now }
        switch moment {
        case .plan, .empty, .year:
            RacePlanView(presenter: RacePlanPresenter(interactor: interactor, router: core, now: now))
        case .races, .nowStep, .days, .you, .summary, .noRace, .yearSummary:
            MakeRacePlanView(presenter: answers(interactor, core))
        case .week, .eased, .health:
            if let week = RacePlanSample.week(in: interactor) { whole(week, interactor, core) }
        case .session, .move, .swimTest, .rideTest:
            if let delegate = RacePlanSample.session(for: moment, in: interactor) { one(delegate, interactor, core) }
        case .proposal:
            RacePlanProposalView(presenter: RacePlanProposalPresenter(interactor: interactor, router: core, now: now))
        case .today, .todayDone, .light:
            today(builder, TodayPresenter(interactor: interactor, router: core, now: moment == .light ? { Date() } : now))
        case .shareBar, .shareRoad, .shareSports:
            share(interactor, core)
        case .training, .lightWorkout:
            training(interactor, builder)
        }
    }

    @ViewBuilder
    private func share(_ interactor: CoreInteractor, _ core: CoreRouter) -> some View {
        if let week = RacePlanSample.lastWeek(in: interactor), let card = moment.shareCard {
            RacePlanShareView(presenter: RacePlanSharePresenter(interactor: interactor, router: core, weekId: week.id, card: card))
        }
    }

    @ViewBuilder
    private func whole(_ week: RacePlan.Week, _ interactor: CoreInteractor, _ core: CoreRouter) -> some View {
        if moment == .health {
            RacePlanHealthView(presenter: health(RacePlanHealthPresenter(interactor: interactor, router: core, weekId: week.id)))
        } else {
            RacePlanWeekView(presenter: RacePlanWeekPresenter(interactor: interactor, router: core, weekId: week.id, now: { RacePlanSample.now }))
        }
    }

    @ViewBuilder
    private func one(_ delegate: RacePlanSessionDelegate, _ interactor: CoreInteractor, _ core: CoreRouter) -> some View {
        let now: () -> Date = { RacePlanSample.now }
        switch moment {
        case .move: RacePlanMoveView(presenter: RacePlanMovePresenter(interactor: interactor, router: core, delegate: delegate, now: now))
        case .session: RacePlanSessionView(presenter: RacePlanSessionPresenter(interactor: interactor, router: core, delegate: delegate, now: now))
        default: RacePlanTestView(presenter: RacePlanTestPresenter(interactor: interactor, router: core, delegate: delegate, now: now))
        }
    }

    private func today(_ builder: CoreBuilder, _ presenter: TodayPresenter) -> some View {
        TodayView(
            presenter: presenter,
            delegate: TodayDelegate(opensOn: { if case .cardio = $0 { moment != .light } else { moment == .light && $0 == .workout } }),
            workoutStage: { builder.todaysWorkoutStage(router: router, delegate: $0) },
            weekCard: { builder.workoutStreakCardView(router: router, delegate: $0) }
        )
    }

    @ViewBuilder
    private func training(_ interactor: CoreInteractor, _ builder: CoreBuilder) -> some View {
        if moment == .training {
            builder.trainingView(delegate: TrainingDelegate(), router: router)
        } else if let delegate = WorkoutTemplateDetailDelegate(
            nextIn: interactor.activeMesocycleRun, sessions: interactor.workoutSessions, light: interactor, onStart: { }
        ) {
            builder.workoutTemplateDetailView(router: router, delegate: delegate)
        }
    }

    private func answers(_ interactor: CoreInteractor, _ core: CoreRouter) -> MakeRacePlanPresenter {
        let presenter = MakeRacePlanPresenter(interactor: interactor, router: core, now: { RacePlanSample.now })
        if moment == .noRace || moment == .yearSummary {
            presenter.onForRacePressed(false)
            presenter.onSportPressed(.swim)
            if moment == .yearSummary { for _ in 0..<MakeRacePlanPresenter.Step.asked { presenter.onNextPressed() } }
            return presenter
        }
        let steps: [RacePlanMoment] = [.races, .nowStep, .days, .you, .summary]
        for _ in 0..<(steps.firstIndex(of: moment) ?? 0) { presenter.onNextPressed() }
        return presenter
    }

    private func health(_ presenter: RacePlanHealthPresenter) -> RacePlanHealthPresenter {
        presenter.onFeelingPressed(.sore)
        presenter.onAreaPressed(.knee)
        presenter.pain = 4
        return presenter
    }
}

@MainActor
private enum RacePlanSample {
    /// A Wednesday in the plan's tenth week, with a hard ride on it.
    static let today = "2027-03-10"
    static var now: Date {
        Date(dayKey: today).flatMap { Calendar.current.date(bySettingHour: 9, minute: 41, second: 0, of: $0) } ?? .now
    }

    static func week(in interactor: CoreInteractor) -> RacePlan.Week? { interactor.racePlan?.week(of: today) }

    static func lastWeek(in interactor: CoreInteractor) -> RacePlan.Week? { interactor.racePlan?.week(of: PlanDay.adding(-7, to: today)) }

    static func session(for moment: RacePlanMoment, in interactor: CoreInteractor) -> RacePlanSessionDelegate? {
        guard let plan = interactor.racePlan, let week = week(in: interactor) else { return nil }
        func first(_ weeks: [RacePlan.Week], where fits: (PlanSession, PlanWorkout?) -> Bool) -> RacePlanSessionDelegate? {
            for week in weeks {
                let content = interactor.shownWeek(week, of: plan)
                if let found = content.matches.planned.first(where: { fits($0.session, content.workouts[$0.index]) }) {
                    return RacePlanSessionDelegate(weekId: week.id, index: found.index)
                }
            }
            return nil
        }
        switch moment {
        case .swimTest: return first(plan.weeks) { $0.kind == .swim && $1?.name == .test }
        case .rideTest: return first(plan.weeks) { $0.kind == .ride && $1?.name == .test }
        default: return first([week]) { session, _ in session.day >= today && session.kind.sport != nil }
        }
    }

    /// All at once: the mock server takes half a second over each.
    private static func together(_ sessions: [CardioSession], _ act: @escaping @MainActor @Sendable (CardioSession) async -> Void) async {
        let tasks = sessions.map { session in Task { await act(session) } }
        for task in tasks { await task.value }
    }

    /// Last week's lifts, which the program logs and the plan doesn't.
    private static func lift(for moment: RacePlanMoment, in interactor: CoreInteractor, of plan: RacePlan) async {
        guard moment.shareCard != nil, let week = lastWeek(in: interactor) else { return }
        for planned in week.week.sessions where planned.kind == .lift {
            guard let start = Date(dayKey: planned.day)?.addingTimeInterval(18 * 3600) else { continue }
            try? await interactor.saveWorkoutSession(WorkoutSessionModel(
                authorId: plan.record.userId, name: "Upper", dateCreated: start, endedAt: start.addingTimeInterval(50 * 60), exercises: []
            ))
        }
    }

    private static func startWithoutRace(for moment: RacePlanMoment, in interactor: CoreInteractor) async {
        guard moment == .year else { return }
        try? await interactor.startRacePlan(.mockWithoutRace, on: today, because: .answers)
        for _ in 0..<50 where interactor.racePlan?.isForRace != false { try? await Task.sleep(for: .milliseconds(100)) }
    }

    /// A plan with a light lift on the day it really is, because the workout's screens go by the phone's clock.
    private static func startWithLightLift(in interactor: CoreInteractor) async {
        let day = Date().dayKey
        var answers = TrainingPlanRecord.mock.answers
        answers.liftDays = Array(1...7)
        answers.restDays = []
        let plans = (0..<12).map { weeks in
            let from = PlanDay.adding(-7 * weeks, to: PlanDay.monday(of: day))
            return TrainingPlanRecord(
                id: "plan-light", userId: TrainingPlanRecord.mock.userId, createdAt: Date(), from: from,
                generator: TrainingPlanRecord.currentGenerator, status: .known(.active),
                races: [PlanRace(day: PlanDay.adding(174, to: from), distance: .known(.half), priority: .known(.main))],
                answers: answers, profile: TrainingPlanRecord.mock.profile, thresholds: TrainingPlanRecord.mock.thresholds
            )
        }
        guard let plan = plans.first(where: { RacePlan($0)?.hasLightLift(on: day, weeks: []) == true }) else { return }
        interactor.askForLighter(nil)
        try? await interactor.startRacePlan(plan, on: day, because: .answers)
        for _ in 0..<50 where interactor.racePlan?.record.id != plan.id { try? await Task.sleep(for: .milliseconds(100)) }
    }

    /// The moments with nothing trained yet.
    private static func startApart(for moment: RacePlanMoment, in interactor: CoreInteractor) async {
        if moment == .empty {
            try? await interactor.endRacePlan(as: .abandoned, on: today)
        } else {
            await startWithLightLift(in: interactor)
        }
    }

    static func make(for moment: RacePlanMoment) async -> CoreInteractor {
        let interactor = CoreInteractor(container: DevPreview.shared.container())
        // Signing the sample in takes a moment.
        for _ in 0..<50 where interactor.racePlan == nil { try? await Task.sleep(for: .milliseconds(100)) }
        await together(interactor.cardioSessions) { try? await interactor.deleteCardioSession(id: $0.id) }
        for _ in 0..<50 where !interactor.cardioSessions.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
        // Answered, so that Today doesn't ask over the picture.
        try? await interactor.setStreakReminder(isEnabled: false)
        if [.empty, .light, .lightWorkout].contains(moment) {
            await startApart(for: moment, in: interactor)
            return interactor
        }
        await startWithoutRace(for: moment, in: interactor)
        guard let plan = interactor.racePlan else { return interactor }
        let isBehind = moment == .proposal
        var done: [CardioSession] = []
        for week in plan.weeks where week.week.monday <= today {
            let content = interactor.shownWeek(week, of: plan)
            let isLow = isBehind && week.week.sunday < today && week.week.monday >= PlanDay.adding(-28, to: today)
            for planned in content.matches.planned where planned.session.day < today || (moment == .todayDone && planned.session.day == today) {
                guard let sport = planned.session.kind.sport else { continue }
                // Half of each of the last weeks, for a plan that no longer fits.
                if isLow, planned.index.isMultiple(of: 2) { continue }
                done.append(CardioSession(doing: planned, sport, in: week, userId: plan.record.userId, now: now))
            }
        }
        await together(done) { try? await interactor.saveCardioSession($0) }
        // The screens read them once, as they open, and they come back a moment after they are saved.
        for _ in 0..<50 where interactor.cardioSessions.count < done.count { try? await Task.sleep(for: .milliseconds(100)) }
        await lift(for: moment, in: interactor, of: plan)
        if moment == .eased, let week = week(in: interactor) {
            try? await interactor.changePlanWeek(week) { $0.sore = [PlanSoreSpot(area: .known(.calf), pain: 4, isWorse: false)] }
        }
        return interactor
    }
}

#Preview("The plan") { RouterView { RacePlanMomentScreen(router: $0, moment: .plan) } }
#Preview("Without a race") { RouterView { RacePlanMomentScreen(router: $0, moment: .year) } }
#Preview("Asked for no race") { RouterView { RacePlanMomentScreen(router: $0, moment: .noRace) } }
#Preview("No plan yet") { RouterView { RacePlanMomentScreen(router: $0, moment: .empty) } }
#Preview("Before saving") { RouterView { RacePlanMomentScreen(router: $0, moment: .summary) } }
#Preview("An eased week") { RouterView { RacePlanMomentScreen(router: $0, moment: .eased) } }
#Preview("A new plan") { RouterView { RacePlanMomentScreen(router: $0, moment: .proposal) } }
#Preview("Sharing a week") { RouterView { RacePlanMomentScreen(router: $0, moment: .shareBar) } }
#Preview("A light lift") { RouterView { RacePlanMomentScreen(router: $0, moment: .light) } }
#Preview("Today") { RouterView { RacePlanMomentScreen(router: $0, moment: .today) } }
