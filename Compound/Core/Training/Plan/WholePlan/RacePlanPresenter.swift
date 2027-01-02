//
//  RacePlanPresenter.swift
//  Compound
//

import SwiftUI

/// The whole plan: every week as a bar, and what the picked one holds.
@Observable
@MainActor
final class RacePlanPresenter {

    private let interactor: RacePlanInteractor
    private let router: RacePlanRouter
    private let now: () -> Date
    private var pickedPlace: Int?

    struct ToGo: Equatable {
        /// "16", and "weeks to the 70.3". Without a race, "6:15" and "hours planned this week".
        let figure: String
        let words: String
    }

    init(interactor: RacePlanInteractor, router: RacePlanRouter, now: @escaping () -> Date = { Date() }) {
        self.interactor = interactor
        self.router = router
        self.now = now
    }

    private var today: String { now().dayKey }
    var wording: PlanWording { PlanWording(user: interactor.currentUser) }
    var plan: RacePlan? { interactor.racePlan }

    /// A plan a newer version of Compound wrote can't be read here.
    var hasUnreadablePlan: Bool { plan == nil && interactor.hasUnreadableRacePlan }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "RacePlanView_Appear"))
    }

    // MARK: - The race

    /// Counted from this week. Nil once the last race, or the year, is over.
    func toGo(in plan: RacePlan) -> ToGo? {
        guard !plan.isOver(on: today) else { return nil }
        guard plan.isForRace else {
            let week = plan.weeks[plan.place(on: today)]
            let hasStarted = week.week.monday <= today
            return ToGo(
                figure: wording.hours(interactor.shownWeek(week, of: plan).plannedMinutes),
                words: hasStarted ? String(localized: "hours planned this week") : String(localized: "hours in your first week")
            )
        }
        guard let race = plan.nextRace(from: today) else { return nil }
        let days = PlanDay.days(from: PlanDay.monday(of: today), to: race.day)
        let weeks = max(1, (days + 6) / 7)
        return ToGo(figure: weeks.formatted(.number.locale(wording.locale)), words: race.distance.toGo(weeks: weeks))
    }

    func races(in plan: RacePlan) -> [SeasonRace] { plan.season.mainRaces }

    func overTitle(of plan: RacePlan) -> String {
        plan.isForRace ? String(localized: "Your season is done") : String(localized: "Your year is done")
    }

    /// The long sessions worth a row: every one in a plan for a race, and only the sports of one without.
    func shows(_ sport: PlanSport, in plan: RacePlan) -> Bool {
        plan.isForRace || plan.record.answers.sports?.contains(.known(sport)) ?? true
    }

    // MARK: - The picked week

    func place(in plan: RacePlan) -> Int { min(pickedPlace ?? plan.place(on: today), plan.weeks.count - 1) }

    func detail(of week: PlanWeek) -> String { "\(wording.date(week.monday)), \(week.phaseTitle)" }

    /// "3:30", "none", or "race" in the week of one.
    func longest(_ sport: PlanSport, in week: PlanWeek) -> String {
        if week.races.contains(where: { $0.priority == .main && (sport == .run || $0.distance.isTriathlon) }) {
            return String(localized: "plan.race", defaultValue: "race")
        }
        let minutes = week.longest(sport)
        return minutes > 0 ? wording.hours(minutes) : String(localized: "plan.none", defaultValue: "none")
    }

    func isThisWeek(at place: Int, in plan: RacePlan) -> Bool {
        (plan.weeks[place].week.monday...plan.weeks[place].week.sunday).contains(today)
    }

    func onPicked(_ place: Int) { pickedPlace = place }

    func onStep(_ step: Int, in plan: RacePlan) {
        pickedPlace = min(max(place(in: plan) + step, 0), plan.weeks.count - 1)
        interactor.playHaptic(option: .selection)
    }

    func onOpenWeekPressed(in plan: RacePlan) {
        router.showRacePlanWeekView(weekId: plan.weeks[place(in: plan)].id)
    }

    // MARK: - Changing it

    var offersNewPlan: Bool { interactor.racePlanProposal(today: today) != nil }

    func onProposalPressed() { router.showRacePlanProposalView() }

    func onChangeAnswersPressed() { router.showMakeRacePlanView() }

    func onStopPressed() {
        router.showConfirmationDialog(
            title: String(localized: "Stop This Plan?"),
            subtitle: String(localized: "What you did is kept. The weeks ahead go."),
            buttons: {
                AnyView(VStack {
                    Button("Stop This Plan", role: .destructive) { Task { @MainActor in await self.stop() } }
                    Button("Cancel", role: .cancel) { }
                })
            }
        )
    }

    func stop() async {
        let isOver = plan?.isOver(on: today) ?? false
        let isSaved = await router.saving("Stop", for: interactor) {
            try await interactor.endRacePlan(as: isOver ? .finished : .abandoned, on: today)
        }
        if isSaved { router.dismissScreen() }
    }
}

extension RaceDistance {
    var isTriathlon: Bool {
        switch self {
        case .sprint, .olympic, .half, .full: true
        case .tenK, .halfMarathon, .marathon: false
        }
    }
}
