//
//  RacePlanProposalPresenter.swift
//  Compound
//

import SwiftUI

/// A new plan from what was really done, beside the one being followed. Nothing changes until it is taken.
@Observable
@MainActor
final class RacePlanProposalPresenter {

    struct Change: Identifiable, Equatable {
        let symbol: String
        let title: String
        let was: String
        let now: String
        var id: String { title }
    }

    private let interactor: RacePlanInteractor
    private let router: RacePlanRouter
    private let now: () -> Date
    /// Worked out once: taking it, or turning it down, ends the reason for it.
    private let proposal: PlanProposal?
    private let plan: RacePlan?
    private let season: TrainingSeason?
    private(set) var isSaving = false

    init(interactor: RacePlanInteractor, router: RacePlanRouter, now: @escaping () -> Date = { Date() }) {
        self.interactor = interactor
        self.router = router
        self.now = now
        plan = interactor.racePlan
        proposal = interactor.racePlanProposal(today: now().dayKey)
        season = proposal.flatMap { [plan] proposal in plan.map { TrainingSeason(proposal.answers, settings: $0.record.planSettings) } }
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "RacePlanProposalView_Appear"))
    }

    var wording: PlanWording { PlanWording(user: interactor.currentUser) }

    /// A race that is now too near for a plan leaves no weeks, and then there is nothing to offer.
    var isOffered: Bool { !(season?.weeks.isEmpty ?? true) }

    // MARK: - Why

    private var stoppedSports: [PlanSport] {
        guard let proposal, let plan else { return [] }
        let before = plan.record.answers.careful.compactMap(\.known)
        return proposal.answers.careful.filter { !before.contains($0) }
    }

    var title: String {
        if !stoppedSports.isEmpty { return String(localized: "A plan that goes easy on that?") }
        return proposal?.reason == .break
            ? String(localized: "A plan for coming back?")
            : String(localized: "A plan that fits the last two weeks?")
    }

    var detail: String {
        switch stoppedSports.first {
        case .run: return String(localized: "You couldn’t run for two weeks. This one keeps running easy.")
        case .ride: return String(localized: "You couldn’t ride for two weeks. This one keeps riding easy.")
        case .swim: return String(localized: "You couldn’t swim for two weeks. This one keeps swimming easy.")
        case nil: break
        }
        guard proposal?.reason != .break else { return String(localized: "You had some time off. This one starts easy and builds again.") }
        guard let (done, planned) = lastTwoWeeks else { return "" }
        return String(localized: "You did about \(wording.hours(done)) of each week’s \(wording.hours(planned)) hours.")
    }

    /// The minutes done and planned in an average one of the two weeks that say how training goes: an easier week, or one
    /// with a race, doesn't.
    private var lastTwoWeeks: (done: Int, planned: Int)? {
        guard let plan else { return nil }
        let today = now().dayKey
        let weeks = plan.weeks.filter { $0.week.sunday < today && !$0.week.isEasier && $0.week.races.isEmpty }
            .suffix(PlanProgressRules.weeks).map { interactor.shownWeek($0, of: plan) }
        guard !weeks.isEmpty else { return nil }
        return (
            PlanRounding.five(Double(weeks.reduce(0) { $0 + $1.matches.doneMinutes }) / Double(weeks.count)),
            PlanRounding.five(Double(weeks.reduce(0) { $0 + $1.plannedMinutes }) / Double(weeks.count))
        )
    }

    // MARK: - What changes

    /// The two plans' weeks side by side, from the new one's first to the next main race, or to the end without one.
    private var weeks: (old: [PlanWeek], new: [PlanWeek]) {
        guard let plan, let season, let first = season.weeks.first else { return ([], []) }
        let race = plan.nextRace(from: first.monday)?.day
        func upToRace(_ weeks: [PlanWeek]) -> [PlanWeek] {
            weeks.filter { week in week.monday >= first.monday && (race.map { week.monday <= $0 } ?? true) }
        }
        return (upToRace(plan.season.weeks), upToRace(season.weeks))
    }

    var fromWords: String {
        guard let monday = season?.weeks.first?.monday else { return "" }
        return String(localized: "From \(wording.fullDate(monday))")
    }

    var changes: [Change] {
        let (old, new) = weeks
        func change(_ symbol: String, _ title: String, _ minutes: ([PlanWeek]) -> Int?) -> Change? {
            guard let was = minutes(old), let now = minutes(new), was > 0 || now > 0 else { return nil }
            return Change(symbol: symbol, title: title, was: wording.hours(was), now: wording.hours(now))
        }
        return [
            change(Symbol.duration, String(localized: "First week")) { $0.first?.minutes },
            change(Symbol.calendar, String(localized: "In four weeks")) { $0.count > 4 ? $0[4].minutes : nil },
            change(Symbol.peak, String(localized: "Biggest week")) { $0.map(\.minutes).max() },
            change(Symbol.ride, String(localized: "Longest ride")) { $0.map { $0.longest(.ride) }.max() },
            change(Symbol.cardio, String(localized: "Longest run")) { $0.map { $0.longest(.run) }.max() }
        ].compactMap(\.self)
    }

    var method: MethodInfo { plan?.isForRace ?? true ? .racePlan : .planWithoutRace }
    var staysSymbol: String { plan?.isForRace ?? true ? Symbol.race : Symbol.calendar }

    /// What the new plan is still for.
    var staysTitle: String {
        guard plan?.isForRace ?? true else { return String(localized: "Your sports and days stay") }
        return (proposal?.answers.races.count ?? 0) == 1 ? String(localized: "Your race day stays") : String(localized: "Your race days stay")
    }

    // MARK: - Choosing

    func onUsePressed() async {
        guard !isSaving, let proposal, let plan, let userId = interactor.userId else { return }
        isSaving = true
        defer { isSaving = false }
        let record = TrainingPlanRecord(proposal.answers, after: plan.record, userId: userId, now: now())
        let isSaved = await router.saving("UseNew", for: interactor) {
            try await interactor.startRacePlan(record, on: now().dayKey, because: proposal.reason)
        }
        if isSaved { router.dismissEnvironment() }
    }

    /// Kept on the week it was asked in, which quiets it for two weeks.
    func onKeepPressed() async {
        guard !isSaving, let plan else { return }
        isSaving = true
        defer { isSaving = false }
        let today = now().dayKey
        let week = plan.week(of: today) ?? plan.weeks[plan.place(on: today)]
        let isSaved = await router.saving("KeepMine", for: interactor) {
            try await interactor.changePlanWeek(week) { $0.declinedOn = today }
        }
        if isSaved { router.dismissEnvironment() }
    }
}

extension TrainingPlanRecord {
    /// A new plan from these answers. What someone can hold, and how they set their plan up, carry over from the one before.
    init(_ input: TrainingSeasonInput, after old: TrainingPlanRecord?, userId: String, now: Date) {
        self.init(
            id: UUID().uuidString,
            userId: userId,
            createdAt: now,
            from: input.from,
            generator: Self.currentGenerator,
            status: .known(.active),
            races: input.races.map { PlanRace($0) },
            answers: PlanAnswers(input),
            profile: old?.profile ?? .known(.standard),
            settings: old?.settings,
            thresholds: old?.thresholds,
            thresholdTests: old?.thresholdTests
        )
    }
}
