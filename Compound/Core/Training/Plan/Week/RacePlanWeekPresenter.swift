//
//  RacePlanWeekPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol RacePlanWeekInteractor: RacePlanShareInteractor {
    func canRequestHealthDataAuthorisation() -> Bool
    func readHealthActivities() async throws -> [HealthActivity]
}

extension CoreInteractor: RacePlanWeekInteractor { }

/// One week of the plan: what is planned, what was done, and how someone is.
@Observable
@MainActor
final class RacePlanWeekPresenter {

    /// A planned session, or a race on its day.
    struct Row: Identifiable, Equatable {
        let id: String
        let day: String
        let content: RowContent
        /// The first of its day, which is where the day is said.
        var showsDay = true
    }

    enum RowContent: Equatable {
        case session(PlanMatches.Planned)
        case race(SeasonRace)
    }

    private let interactor: RacePlanWeekInteractor
    private let router: RacePlanRouter
    private let weekId: String
    private let defaults: UserDefaults
    private let now: () -> Date
    private var activities: [HealthActivity] = []
    private(set) var isSaving = false

    init(
        interactor: RacePlanWeekInteractor, router: RacePlanRouter, weekId: String,
        defaults: UserDefaults = .standard, now: @escaping () -> Date = { Date() }
    ) {
        self.interactor = interactor
        self.router = router
        self.weekId = weekId
        self.defaults = defaults
        self.now = now
    }

    private var today: String { now().dayKey }
    var wording: PlanWording { PlanWording(user: interactor.currentUser) }
    var thresholds: PlanThresholds { interactor.racePlan?.record.thresholds?.planThresholds ?? PlanThresholds() }

    /// Nil once the plan is gone, which closes nothing by itself.
    var content: RacePlanWeek? {
        guard let plan = interactor.racePlan, let week = plan.weeks.first(where: { $0.id == weekId }) else { return nil }
        return interactor.shownWeek(week, of: plan, activities: activities)
    }

    /// "Week 12", by its place among all the weeks trained.
    var title: String {
        guard let place = interactor.racePlan?.weeks.firstIndex(where: { $0.id == weekId }) else { return "" }
        return String(localized: "Week \(place + 1)")
    }

    func rows(of content: RacePlanWeek) -> [Row] {
        let sessions = content.matches.planned.map { Row(id: "session-\($0.index)", day: $0.session.day, content: .session($0)) }
        let races = content.week.week.races.map { Row(id: "race-\($0.day)", day: $0.day, content: .race($0)) }
        var rows = (sessions + races).stablySorted(by: \.day)
        for index in rows.indices.dropFirst() { rows[index].showsDay = rows[index].day != rows[index - 1].day }
        return rows
    }

    /// Only a week with something done in it makes a card.
    var canShare: Bool { interactor.shareContent(ofWeek: weekId).map { !$0.sessions.isEmpty } ?? false }

    func onSharePressed() { router.showRacePlanShareView(weekId: weekId) }

    func onViewAppear() async {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "RacePlanWeekView_Appear"))
        // Asked for only where someone has already said yes to it, in Past Workouts.
        guard PastRunsPresenter.isConnected(interactor.userId ?? "", in: defaults), interactor.canRequestHealthDataAuthorisation() else { return }
        do {
            activities = try await interactor.readHealthActivities()
        } catch {
            interactor.trackEvent(eventName: "RacePlan_ReadHealth_Fail", parameters: error.eventParameters, type: .severe)
        }
    }

    func onSessionPressed(_ planned: PlanMatches.Planned) {
        router.showRacePlanSessionView(delegate: RacePlanSessionDelegate(weekId: weekId, index: planned.index))
    }

    // MARK: - How someone is

    /// Only the week someone is in can change for how they are.
    func asksHowYouAre(_ content: RacePlanWeek) -> Bool {
        (content.week.week.monday...content.week.week.sunday).contains(today)
    }

    /// What was said of this week: "Calf, 6 of 10".
    func state(_ content: RacePlanWeek) -> String? {
        guard let health = content.record?.state.health else { return nil }
        if let spot = health.sore?.first { return String(localized: "\(spot.area.title), \(spot.pain) of 10") }
        switch health.illness {
        case .headCold: return String(localized: "A head cold")
        case .feverOrChest: return String(localized: "Ill, with a fever or in the chest")
        case nil: break
        }
        return health.daysOff.map { String(localized: "Back after \($0) days") }
    }

    func onHowPressed() { router.showRacePlanHealthView(weekId: weekId) }

    var notes: [PlanHealthWords] {
        guard let content else { return [] }
        return PlanHealthWords.all(for: content)
    }

    // MARK: - From Apple Health

    /// What counting it would do: "For Wednesday's ride", or nothing when it stands for none.
    func detail(of offer: PlanMatches.Offer) -> String {
        let length = wording.spoken(offer.activity.minutes)
        guard offer.index != nil else { return String(localized: "\(wording.weekday(offer.day)), \(length). It wasn’t planned.") }
        return String(localized: "\(wording.weekday(offer.day)), \(length)")
    }

    func onCountPressed(_ offer: PlanMatches.Offer, in content: RacePlanWeek) async {
        guard !isSaving, let userId = interactor.userId else { return }
        isSaving = true
        defer { isSaving = false }
        _ = await router.saving("CountHealth", for: interactor) {
            try await interactor.saveCardioSession(CardioSession(offer, userId: userId, planId: content.week.planId, createdAt: now()))
        }
    }

    // MARK: - What wasn't planned

    func onExtraPressed(_ session: CardioSession) {
        router.showConfirmationDialog(
            title: String(localized: "Take This Out of Your Week?"),
            subtitle: nil,
            buttons: {
                AnyView(VStack {
                    Button("Take It Out", role: .destructive) { Task { @MainActor in await self.remove(session) } }
                    Button("Cancel", role: .cancel) { }
                })
            }
        )
    }

    func remove(_ session: CardioSession) async {
        _ = await router.saving("RemoveSession", for: interactor) { try await interactor.deleteCardioSession(id: session.id) }
    }
}
